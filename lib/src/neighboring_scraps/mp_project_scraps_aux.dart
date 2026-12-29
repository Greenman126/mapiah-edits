// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/auxiliary/th_join_index_aux.dart';
import 'package:mapiah/src/auxiliary/th_station_index_aux.dart';
import 'package:mapiah/src/auxiliary/th_written_join_aux.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_data/th_data_element.dart';
import 'package:mapiah/src/elements/th_data/th_equate.dart';
import 'package:mapiah/src/elements/th_project/th2_file_node.dart';
import 'package:mapiah/src/elements/th_project/th_centreline_node.dart';
import 'package:mapiah/src/elements/th_project/th_data_file_node.dart';
import 'package:mapiah/src/elements/th_project/th_project_node.dart';
import 'package:mapiah/src/elements/th_project/th_survey_node.dart';
import 'package:mapiah/src/elements/th_station_index/th_join_entry.dart';
import 'package:mapiah/src/elements/th_station_index/th_join_index.dart';
import 'package:mapiah/src/elements/th_station_index/th_written_join.dart';
import 'package:mapiah/src/mp_file_read_write/th_project_path_resolver.dart';
import 'package:mapiah/src/neighboring_scraps/mp_centreline_measures_reader.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_joins.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';

/// Reads from a project what tells where its scraps go: the survey and the
/// `join` lines.
class MPProjectScrapsAux {
  const MPProjectScrapsAux._();

  /// What the centrelines of the project whose tree starts at [root] measure.
  static MPSurveyMeasures measuresOf(THProjectNode? root) {
    final MPSurveyMeasures measures = MPSurveyMeasures();

    for (final THProjectNode node
        in root?.withDescendants() ?? const <THProjectNode>[]) {
      switch (node) {
        case THCentrelineNode():
          MPCentrelineMeasuresReader.read(
            centreline: node.centreline,
            namespace: THStationIndexAux.namespaceOf(node),
            measures: measures,
            surveyDeclination: _declinationAround(node),
          );
        case THSurveyNode():
          _addEquates(measures, node.survey.children, <String>[
            if (node.survey.createsNamespace) node.survey.surveyId,
            ...THStationIndexAux.namespaceOf(node),
          ]);
        case THDataFileNode():
          _addEquates(
            measures,
            node.dataFile.elements,
            THStationIndexAux.namespaceOf(node),
          );
      }
    }

    return measures;
  }

  static void _addEquates(
    MPSurveyMeasures measures,
    List<THDataElement> elements,
    List<String> namespace,
  ) {
    for (final THEquate equate in elements.whereType<THEquate>()) {
      measures.equates.add(<String>[
        for (final String station in equate.stations)
          THStationIndexAux.fullName(station, namespace),
      ]);
    }
  }

  /// The declination of the nearest survey around [node] that has one.
  static double? _declinationAround(THProjectNode node) {
    final Set<THProjectNode> visited = Set<THProjectNode>.identity();
    THProjectNode? current = node.parent;

    while ((current != null) && visited.add(current)) {
      final double? declination = (current is THSurveyNode)
          ? MPCentrelineMeasuresReader.declinationOfSurveyLine(
              current.survey.originalLine,
            )
          : null;

      if (declination != null) {
        return declination;
      }

      current = current.parent;
    }

    return null;
  }

  /// The `join` lines of the project whose tree starts at [root], those of
  /// its `.th` files and those of its `.th2` files, whose content [th2FileOf]
  /// gives.
  static List<MPProjectJoin> joinsOf({
    required THProjectNode? root,
    required TH2File? Function(TH2FileNode node) th2FileOf,
  }) {
    final List<THWrittenJoin> written = THWrittenJoinAux.list(root);

    for (final TH2FileNode node in THWrittenJoinAux.th2NodesOf(root)) {
      final TH2File? th2File = th2FileOf(node);

      if (th2File != null) {
        written.addAll(
          THWrittenJoinAux.listTH2(
            node: node,
            th2File: th2File,
            lineOf: (int mpID) => 0,
          ),
        );
      }
    }

    if (written.isEmpty) {
      return const <MPProjectJoin>[];
    }

    final THJoinIndex index = THJoinIndexAux.build(
      root: root,
      th2FileOf: th2FileOf,
    );

    return <MPProjectJoin>[
      for (final THWrittenJoin join in written)
        MPProjectJoin(
          items: THWrittenJoinAux.entriesOf(join, index)
              .map((THJoinEntry entry) => _itemOf(entry, th2FileOf))
              .nonNulls
              .toList(),
          count: int.tryParse(join.join.rawCount ?? '') ?? 1,
        ),
    ];
  }

  static MPJoinItem? _itemOf(
    THJoinEntry entry,
    TH2File? Function(TH2FileNode node) th2FileOf,
  ) {
    final THJoinObject? object = entry.object;
    final THProjectNode? node = object?.node;
    final int? mpID = object?.mpID;

    if ((object == null) || (node is! TH2FileNode) || (mpID == null)) {
      return null;
    }

    return (
      scrap: (
        filePath: THProjectPathResolver.canonicalize(node.absolutePath),
        mpID: object.isScrap
            ? mpID
            : th2FileOf(node)!.elementByMPID(mpID).parentMPID,
      ),
      elementMPID: object.isScrap ? null : mpID,
      mark: entry.mark,
    );
  }
}
