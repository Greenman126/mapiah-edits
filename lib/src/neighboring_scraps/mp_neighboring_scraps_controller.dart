// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/th_station_index_aux.dart';
import 'package:mapiah/src/auxiliary/th_written_join_aux.dart';
import 'package:mapiah/src/controllers/mp_settings_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th_project_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/th_project/th2_file_node.dart';
import 'package:mapiah/src/mp_file_read_write/th_project_path_resolver.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_finder.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_painters_aux.dart';
import 'package:mapiah/src/neighboring_scraps/mp_project_scraps_aux.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_joins.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_position.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';
import 'package:mapiah/src/painters/types/mp_canvas_recording.dart';
import 'package:mobx/mobx.dart';

/// The survey of a project, and where its scraps go by it.
class _ProjectSurvey {
  final MPStationNetwork network;

  final Expando<MPScrapPosition> positions = Expando<MPScrapPosition>();

  _ProjectSurvey(MPSurveyMeasures measures)
    : network = MPStationNetwork(measures);
}

/// The scraps of a file, as they were at a revision of it.
typedef _FileSketches = ({
  int modelRevision,
  String namespace,
  List<MPScrapSketch> sketches,
});

/// A `.th2` file whose scraps can be neighbors.
typedef _ScrapsFile = ({
  String path,
  List<String> namespace,
  TH2FileEditController controller,
});

/// The scraps around the active one of a drawing, where the finished map will
/// have them, while the setting is on.
class MPNeighboringScrapsController {
  static const MPSettingID settingID =
      MPSettingID.TH2Edit_ShowNeighboringScraps;

  /// By the station index of the project, which each parse builds again.
  static final Expando<_ProjectSurvey> _surveys = Expando<_ProjectSurvey>();

  /// By file, as more than one drawing may show its scraps.
  static final Expando<_FileSketches> _sketchesByFile =
      Expando<_FileSketches>();

  final TH2FileEditController th2FileEditController;

  /// Changes when files that were being read are ready.
  final Observable<int> _loadsRevision = Observable<int>(0);

  bool _isLoading = false;

  /// The files being read, and those that couldn't be, which aren't tried
  /// again. A file that was read can be needed again, as closing its tab
  /// forgets it.
  final Set<String> _requestedPaths = <String>{};

  late final Computed<List<MPNeighboringScrap>> _neighbors =
      Computed<List<MPNeighboringScrap>>(_newNeighbors);

  late final Computed<Set<int>> _placedScrapMPIDs = Computed<Set<int>>(
    () => <int>{
      for (final MPNeighboringScrap neighbor in _neighbors.value)
        if (_isFromThisFile(neighbor)) neighbor.sketch.scrap.mpID,
    },
    equals: const SetEquality<int>().equals,
  );

  late final Computed<MPCanvasRecording?> _recording =
      Computed<MPCanvasRecording?>(_newRecording);

  MPNeighboringScrapsController({required this.th2FileEditController});

  /// Whether the setting is on. Observable.
  static bool get isEnabled {
    final MPSettingsController settingsController =
        mpLocator.mpSettingsController;

    settingsController.getTrigger(settingID);

    return settingsController.getBoolWithDefault(settingID);
  }

  static void toggleSetting() {
    final MPSettingsController settingsController =
        mpLocator.mpSettingsController;

    settingsController.setBool(
      settingID,
      !settingsController.getBoolWithDefault(settingID),
    );
  }

  /// The survey of the open project, read once each time it is parsed.
  static _ProjectSurvey get _projectSurvey {
    final THProjectController projectController = mpLocator.thProjectController;

    return _surveys[projectController.stationIndex] ??= _ProjectSurvey(
      MPProjectScrapsAux.measuresOf(projectController.projectRootNode),
    );
  }

  /// The stations and shots of the open project.
  static MPStationNetwork get projectNetwork => _projectSurvey.network;

  /// Those to show now: none while the setting is off. Observable.
  List<MPNeighboringScrap> get neighbors => _neighbors.value;

  /// The scraps of this file that are among [neighbors], so they aren't also
  /// drawn where they are in the file. Observable.
  Set<int> get placedScrapMPIDs => _placedScrapMPIDs.value;

  /// The drawing of [neighbors], which the canvas and the loupe share, or
  /// null without any. Read inside an `Observer`, it is the same one until
  /// something in it changes.
  MPCanvasRecording? get recording => _recording.value;

  bool _isFromThisFile(MPNeighboringScrap neighbor) =>
      identical(neighbor.sketch.th2File, th2FileEditController.th2File);

  MPCanvasRecording? _newRecording() {
    final List<MPNeighboringScrap> shown = neighbors
        .where(
          (MPNeighboringScrap neighbor) =>
              !_isFromThisFile(neighbor) ||
              th2FileEditController.hideElementController.isScrapVisible(
                neighbor.sketch.scrap.mpID,
              ),
        )
        .toList();

    if (shown.isEmpty) {
      return null;
    }

    th2FileEditController.redrawTriggerAllElementsExceptPan;
    th2FileEditController.redrawTriggerNonSelectedElements;

    return MPCanvasRecording(
      painters: MPNeighboringScrapsPaintersAux.of(
        th2FileEditController: th2FileEditController,
        neighbors: shown,
      ),
    );
  }

  /// The canvas must go on without them if something in the project isn't as
  /// expected, so an error is logged and shows none.
  List<MPNeighboringScrap> _newNeighbors() {
    if (!isEnabled || !th2FileEditController.isFileLoaded) {
      return const <MPNeighboringScrap>[];
    }

    try {
      return _findNeighbors();
    } on Object catch (error, stackTrace) {
      mpLocator.mpLog.e(
        'Failed to find the neighboring scraps',
        error: error,
        stackTrace: stackTrace,
      );

      return const <MPNeighboringScrap>[];
    }
  }

  List<MPNeighboringScrap> _findNeighbors() {
    final THProjectController projectController = mpLocator.thProjectController;
    final THScrap? activeScrap = _activeScrap;

    /// Each one makes this run again when the project is parsed again, or
    /// when files are read.
    projectController.projectRootNode;
    projectController.projectErrors;
    _loadsRevision.value;

    if (activeScrap == null) {
      return const <MPNeighboringScrap>[];
    }

    final String path = THProjectPathResolver.canonicalize(
      th2FileEditController.th2File.filename,
    );
    final bool isInProject = projectController.th2FileNodeAt(path) != null;
    final Map<TH2FileNode, TH2FileEditController> controllers = isInProject
        ? _readControllers()
        : const <TH2FileNode, TH2FileEditController>{};
    final Map<MPScrapKey, MPScrapSketch> sketches = <MPScrapKey, MPScrapSketch>{
      for (final _ScrapsFile file in _filesOf(controllers, path))
        for (final MPScrapSketch sketch in _sketchesOf(file))
          sketch.key: sketch,
    };
    final _ProjectSurvey survey = isInProject
        ? _projectSurvey
        : _ProjectSurvey(MPSurveyMeasures());
    final List<MPProjectJoin> joins = MPProjectScrapsAux.joinsOf(
      root: isInProject ? projectController.projectRootNode : null,
      th2FileOf: (TH2FileNode node) => controllers[node]?.th2File,
    );

    return MPNeighboringScrapsFinder(
      sketches: sketches,
      joins: joins,
      network: survey.network,
      positions: survey.positions,
    ).neighborsOf((filePath: path, mpID: activeScrap.mpID));
  }

  THScrap? get _activeScrap {
    final int mpID = th2FileEditController.activeScrapID;
    final THElement? scrap = (mpID > 0)
        ? th2FileEditController.th2File.tryElementByMPID(mpID)
        : null;

    return (scrap is THScrap) ? scrap : null;
  }

  /// The files already read of the project's `.th2` files. It starts reading
  /// the others.
  Map<TH2FileNode, TH2FileEditController> _readControllers() {
    final List<TH2FileNode> nodes = THWrittenJoinAux.th2NodesOf(
      mpLocator.thProjectController.projectRootNode,
    );
    final Map<TH2FileNode, TH2FileEditController> controllers =
        Map<TH2FileNode, TH2FileEditController>.identity();
    final List<String> unreadPaths = <String>[];

    for (final TH2FileNode node in nodes) {
      final TH2FileEditController? controller = mpLocator.mpGeneralController
          .getTH2FileEditControllerIfExists(node.absolutePath);

      if ((controller == null) ||
          (!controller.isFileLoaded && (controller.loadError == null))) {
        unreadPaths.add(node.absolutePath);
      } else if (controller.isFileLoaded && !controller.isBroken) {
        controllers[node] = controller;
      }
    }

    unreadPaths.removeWhere(_requestedPaths.contains);

    if (unreadPaths.isNotEmpty && !_isLoading) {
      _isLoading = true;
      _requestedPaths.addAll(unreadPaths);
      unawaited(Future<void>(() => _load(unreadPaths)));
    }

    return controllers;
  }

  /// Reads the files at [paths], one at a time so the interface goes on. The
  /// ones that can't be read are left out: the read itself logs why.
  Future<void> _load(List<String> paths) async {
    for (final String path in paths) {
      if (th2FileEditController.isDisposed) {
        return;
      }

      try {
        final TH2FileEditController controller = mpLocator.mpGeneralController
            .getTH2FileEditController(filename: path);

        await controller.load();

        if (controller.isFileLoaded) {
          _requestedPaths.remove(path);
        }
      } on Object {
        continue;
      }
    }

    _isLoading = false;
    runInAction(() => _loadsRevision.value++);
  }

  /// The files of [controllers], or only this one, at [path], when it isn't
  /// in the project.
  List<_ScrapsFile> _filesOf(
    Map<TH2FileNode, TH2FileEditController> controllers,
    String path,
  ) => controllers.isEmpty
      ? <_ScrapsFile>[
          (
            path: path,
            namespace: const <String>[],
            controller: th2FileEditController,
          ),
        ]
      : <_ScrapsFile>[
          for (final MapEntry<TH2FileNode, TH2FileEditController> file
              in controllers.entries)
            (
              path: THProjectPathResolver.canonicalize(file.key.absolutePath),
              namespace: THStationIndexAux.namespaceOf(file.key),
              controller: file.value,
            ),
        ];

  /// Of a file that didn't change, they are the same ones as the last time.
  List<MPScrapSketch> _sketchesOf(_ScrapsFile file) {
    final TH2File th2File = file.controller.th2File;
    final int modelRevision = file.controller.modelRevision;
    final String namespace = file.namespace.join('.');
    final _FileSketches? kept = _sketchesByFile[th2File];

    if ((kept != null) &&
        (kept.modelRevision == modelRevision) &&
        (kept.namespace == namespace)) {
      return kept.sketches;
    }

    final List<MPScrapSketch> sketches = <MPScrapSketch>[
      for (final THScrap scrap in th2File.getScraps())
        MPScrapSketch.of(
          scrap: scrap,
          th2File: th2File,
          filePath: file.path,
          namespace: file.namespace,
        ),
    ];

    _sketchesByFile[th2File] = (
      modelRevision: modelRevision,
      namespace: namespace,
      sketches: sketches,
    );

    return sketches;
  }
}
