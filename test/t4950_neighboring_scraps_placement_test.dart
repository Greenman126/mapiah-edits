// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/th_station_index_aux.dart';
import 'package:mapiah/src/auxiliary/th_written_join_aux.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/th_project/th2_file_node.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th_project_path_resolver.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_finder.dart';
import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';
import 'package:mapiah/src/neighboring_scraps/mp_project_scraps_aux.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';

import 'th_test_aux.dart';

/// Therion rounds what it exports.
const double _toleranceInMetres = 0.015;

/// Of the test maps, exported with `scale 1 10`.
const double _mapUnitsPerMetre = 100 / 2.54 * 10;

/// The points of each element of the scraps, by the scrap's name, that
/// Therion wrote to [file] with `export map -fmt th2`.
Map<String, List<List<Offset>>> _readTherionMap(File file) {
  final Map<String, List<List<Offset>>> scraps = <String, List<List<Offset>>>{};
  List<List<Offset>> elements = <List<Offset>>[];
  List<Offset>? line;

  for (final String text in file.readAsLinesSync()) {
    final List<String> words = text.trim().split(RegExp(r'\s+'));

    switch (words.first) {
      case 'scrap':
        elements = scraps[words[1].split('.').first] = <List<Offset>>[];
      case 'point':
        elements.add(<Offset>[
          Offset(double.parse(words[1]), double.parse(words[2])),
        ]);
      case 'line':
        line = <Offset>[];
        elements.add(line);
      case 'endline':
        line = null;
      default:
        if ((line != null) && (double.tryParse(words.first) != null)) {
          line.add(
            Offset(
              double.parse(words[words.length - 2]),
              double.parse(words.last),
            ),
          );
        }
    }
  }

  return scraps;
}

/// As [_readTherionMap], of a scrap as it is drawn. In a flipped one Therion
/// writes the lines the other way round.
List<List<Offset>> _drawnPoints(MPScrapSketch sketch) => <List<Offset>>[
  for (final THElement element in sketch.scrap.getChildren(sketch.th2File))
    if (element is THPoint)
      <Offset>[element.position.coordinates]
    else if (element is THLine)
      sketch.lines[element.mpID]!.points,
];

/// The places of the scraps on the map are compared with those of Therion
/// 6.2.0, in `therion_map.txt`, for two caves made for this:
/// * `plan`: two files with units, declinations, backsights, splays, a loop
///   and joins by line, by scrap and with a mark;
/// * `extended`: an extended elevation with a loop, a flipped scrap and
///   levelled lines.
void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();

  Future<MPNeighboringScrapsFinder> openCave(String name) async {
    await mpLocator.thProjectController.openProject(
      THTestAux.testPath('neighboring_scraps/$name/thconfig'),
    );

    final root = mpLocator.thProjectController.projectRootNode;
    final Map<TH2FileNode, TH2File> files =
        Map<TH2FileNode, TH2File>.identity();

    for (final TH2FileNode node in THWrittenJoinAux.th2NodesOf(root)) {
      final TH2FileEditController controller = mpLocator.mpGeneralController
          .getTH2FileEditController(filename: node.absolutePath);

      await controller.load();
      files[node] = controller.th2File;
    }

    return MPNeighboringScrapsFinder(
      sketches: <MPScrapKey, MPScrapSketch>{
        for (final MapEntry<TH2FileNode, TH2File> file in files.entries)
          for (final THScrap scrap in file.value.getScraps())
            (
              filePath: THProjectPathResolver.canonicalize(
                file.key.absolutePath,
              ),
              mpID: scrap.mpID,
            ): MPScrapSketch.of(
              scrap: scrap,
              th2File: file.value,
              filePath: THProjectPathResolver.canonicalize(
                file.key.absolutePath,
              ),
              namespace: THStationIndexAux.namespaceOf(file.key),
            ),
      },
      joins: MPProjectScrapsAux.joinsOf(
        root: root,
        th2FileOf: (TH2FileNode node) => files[node],
      ),
      network: MPStationNetwork(MPProjectScrapsAux.measuresOf(root)),
    );
  }

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  tearDown(() {
    mpLocator.thProjectController.closeProject();
  });

  for (final (String cave, int scrapCount) in <(String, int)>[
    ('plan', 4),
    ('extended', 2),
  ]) {
    test('the scraps of the $cave cave are where Therion puts them', () async {
      final MPNeighboringScrapsFinder finder = await openCave(cave);
      final Map<String, List<List<Offset>>> therionMap = _readTherionMap(
        File(THTestAux.testPath('neighboring_scraps/$cave/therion_map.txt')),
      );
      final List<(String, Offset, Offset)> places =
          <(String, Offset, Offset)>[];

      expect(finder.sketches, hasLength(scrapCount));

      for (final MPScrapSketch sketch in finder.sketches.values) {
        final Offset Function(Offset point) place = finder.mapPlacesOf(
          sketch.key,
        );
        final List<List<Offset>> drawn = _drawnPoints(sketch);
        final List<List<Offset>> placed = therionMap[sketch.scrap.thID]!;

        expect(placed, hasLength(drawn.length));

        for (final (int element, List<Offset> points) in drawn.indexed) {
          expect(placed[element], hasLength(points.length));

          for (final (int index, Offset point) in points.indexed) {
            places.add((
              '${sketch.scrap.thID}, element $element, point $index',
              place(point),
              placed[element][index] / _mapUnitsPerMetre,
            ));
          }
        }
      }

      /// Therion moves the whole map to its page.
      final Offset shift =
          places
              .map(((String, Offset, Offset) place) => place.$3 - place.$2)
              .reduce((Offset a, Offset b) => a + b) /
          places.length.toDouble();

      for (final (String name, Offset own, Offset therion) in places) {
        expect(
          (own + shift - therion).distance,
          lessThan(_toleranceInMetres),
          reason: name,
        );
      }
    });
  }

  test('the neighbors are fitted to the scrap being drawn: their joined '
      'points and shared stations are where it has them', () async {
    final MPNeighboringScrapsFinder finder = await openCave('extended');
    final Map<String, MPScrapSketch> sketches = <String, MPScrapSketch>{
      for (final MPScrapSketch sketch in finder.sketches.values)
        sketch.scrap.thID: sketch,
    };
    final MPScrapSketch active = sketches['xa']!;
    final MPNeighboringScrap neighbor = finder.neighborsOf(active.key).single;

    expect(neighbor.sketch, sketches['xb']);
    expect(neighbor.isMirrored, isTrue);

    void expectAt(Offset point, Offset expected) =>
        expect((neighbor.place(point) - expected).distance, lessThan(1e-6));

    /// The wall `sw2` starts where `sw1` ends, and both have the station c.
    expectAt(const Offset(405, 170), const Offset(178, 175));
    expectAt(const Offset(400, 156), const Offset(172, 156));

    /// What points up or right in a drawing mirrored and turned to the right,
    /// and drawn twice as large.
    final MPNeighboringScrap mirrored = MPNeighboringScrap(
      sketch: neighbor.sketch,
      place: (Offset point) => Offset(point.dy, point.dx) * 2,
      isMirrored: true,
    );

    expect(mirrored.azimuthAt(const Offset(3, 4), 0), closeTo(90, 1e-6));
    expect(mirrored.azimuthAt(const Offset(3, 4), 90), closeTo(0, 1e-6));
    expect(mirrored.scaleAt(const Offset(3, 4)), closeTo(2, 1e-6));
  });

  test(
    'a scrap only has as neighbors those near it, of its projection',
    () async {
      final MPNeighboringScrapsFinder finder = await openCave('plan');
      final Map<String, Set<String>> neighbors = <String, Set<String>>{
        for (final MPScrapSketch sketch in finder.sketches.values)
          sketch.scrap.thID: <String>{
            for (final MPNeighboringScrap neighbor in finder.neighborsOf(
              sketch.key,
            ))
              neighbor.sketch.scrap.thID,
          },
      };

      expect(neighbors, <String, Set<String>>{
        'up1': <String>{'up2'},
        'up2': <String>{'up1', 'low'},
        'low': <String>{'up2', 'low2'},
        'low2': <String>{'low'},
      });
    },
  );

  test('a plane similarity is undone by its inverse, also mirrored', () {
    const MPPlaneSimilarity similarity = MPPlaneSimilarity(
      a: 2,
      b: -0.5,
      shift: Offset(3, 7),
      isMirrored: true,
    );
    const Offset point = Offset(-11, 4);

    expect(
      (similarity.inverse.apply(similarity.apply(point)) - point).distance,
      lessThan(1e-9),
    );
  });
}
