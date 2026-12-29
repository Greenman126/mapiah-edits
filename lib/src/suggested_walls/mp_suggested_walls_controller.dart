// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/th_station_index_aux.dart';
import 'package:mapiah/src/commands/factories/mp_command_factory.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/commands/types/mp_command_description_type.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th_project_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/th_project/th2_file_node.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/mp_file_read_write/th_project_path_resolver.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_controller.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';
import 'package:mapiah/src/suggested_walls/mp_wall_suggestion.dart';
import 'package:mobx/mobx.dart';

/// Why there is nothing to suggest walls from.
enum MPNoSuggestedWallsReason { noMeasurements, noProject, noStations }

/// Suggests the walls of the active scrap of a drawing: it shows them first,
/// and adds them to the drawing only when told to.
class MPSuggestedWallsController {
  final TH2FileEditController th2FileEditController;

  final Observable<bool> _isShowing = Observable<bool>(false);

  late final Computed<MPWallSuggestion?> _suggestion =
      Computed<MPWallSuggestion?>(
        _newSuggestion,
        name: 'MPSuggestedWallsController.suggestion',
      );

  MPSuggestedWallsController({required this.th2FileEditController});

  /// Whether the suggestion, or why there isn't any, is on the canvas.
  /// Observable.
  bool get isShowing => _isShowing.value;

  void toggle() {
    if (!isShowing && th2FileEditController.isMeasuring) {
      th2FileEditController.toggleMeasuring();
    }
    runInAction(() => _isShowing.value = !_isShowing.value);
  }

  void cancel() => runInAction(() => _isShowing.value = false);

  /// It follows the drawing and the survey. Null outside a project, or while
  /// it isn't shown. Observable.
  MPWallSuggestion? get suggestion => _suggestion.value;

  /// Null when there are walls to add. Observable.
  MPNoSuggestedWallsReason? get noWallsReason {
    final MPWallSuggestion? found = suggestion;

    if (found == null) {
      return MPNoSuggestedWallsReason.noProject;
    } else if (found.stationCount == 0) {
      return MPNoSuggestedWallsReason.noStations;
    } else if (found.walls.isEmpty) {
      return MPNoSuggestedWallsReason.noMeasurements;
    }

    return null;
  }

  THScrap? get _activeScrap {
    final THElement? scrap = th2FileEditController.th2File.tryElementByMPID(
      th2FileEditController.activeScrapID,
    );

    return (scrap is THScrap) ? scrap : null;
  }

  MPWallSuggestion? _newSuggestion() {
    if (!isShowing || !th2FileEditController.isFileLoaded) {
      return null;
    }

    final THProjectController projectController = mpLocator.thProjectController;

    /// Read for MobX: the project was parsed again, or the drawing changed.
    projectController.projectRootNode;
    th2FileEditController.modelRevision;

    final THScrap? scrap = _activeScrap;
    final String path = THProjectPathResolver.canonicalize(
      th2FileEditController.th2File.filename,
    );
    final TH2FileNode? node = projectController.th2FileNodeAt(path);

    if ((scrap == null) || (node == null)) {
      return null;
    }

    return MPWallSuggestion.of(
      MPScrapSketch.of(
        scrap: scrap,
        th2File: th2FileEditController.th2File,
        filePath: path,
        namespace: THStationIndexAux.namespaceOf(node),
      ),
      MPNeighboringScrapsController.projectNetwork,
    );
  }

  /// Adds the walls to the active scrap, in one step to undo.
  void addWalls() {
    final List<MPSuggestedWall> walls =
        suggestion?.walls ?? const <MPSuggestedWall>[];

    if (walls.isNotEmpty) {
      th2FileEditController.execute(
        MPCommandFactory.multipleCommandsFromList(
          commandsList: walls.map(_newWallCommand).toList(),
          descriptionType: MPCommandDescriptionType.addLines,
          completionType:
              MPMultipleElementsCommandCompletionType.elementsListChanged,
        ),
      );
    }

    cancel();
  }

  MPCommand _newWallCommand(MPSuggestedWall wall) {
    final THLine line = THLine.fromString(
      parentMPID: th2FileEditController.activeScrapID,
      lineTypeString: THLineType.wall.name,
    );
    final int decimalPositions = th2FileEditController.currentDecimalPositions;

    THPositionPart position(Offset point) =>
        THPositionPart(coordinates: point, decimalPositions: decimalPositions);

    if (wall.isInner) {
      line.addUpdateOption(
        THOutlineCommandOption(
          parentMPID: line.mpID,
          choice: THOptionChoicesOutlineType.inChoice,
        ),
      );
    }

    return MPCommandFactory.addLineFromLineChildren(
      line: line,
      typeSubtype: MPPLATypeSubtype(
        pla: MPPLAType.line,
        type: THLineType.wall.name,
        subtype: '',
      ),
      lineChildren: <THElement>[
        THStraightLineSegment(
          parentMPID: line.mpID,
          endPoint: position(wall.points.first),
        ),
        for (final (int index, (Offset, Offset) controls)
            in wall.controlPoints.indexed)
          THBezierCurveLineSegment(
            parentMPID: line.mpID,
            controlPoint1: position(controls.$1),
            controlPoint2: position(controls.$2),
            endPoint: position(wall.points[index + 1]),
          ),
        THEndline(parentMPID: line.mpID),
      ],
      th2FileEditController: th2FileEditController,
      applyDefaultOptions: false,
      setUsedLinetype: false,
      linePositionInParent: th2FileEditController.elementEditController
          .newElementPositionInActiveScrap(),
    );
  }
}
