// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_controller.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';
import 'package:mapiah/src/suggested_walls/mp_suggested_walls_controller.dart';
import 'package:mapiah/src/suggested_walls/mp_wall_suggestion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'th2_file_tabs_page_test_aux.dart';
import 'th_test_aux.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '/tmp';
}

/// Three stations in a line to the east, 10 m apart, at 10 units a metre.
const List<String> _straightStations = <String>[
  'point 0 0 station -name 1',
  'point 100 0 station -name 2',
  'point 200 0 station -name 3',
];

void main() {
  THTestAux.ensureTestEnvironment();
  PathProviderPlatform.instance = _FakePathProviderPlatform();

  final MPLocator mpLocator = MPLocator();
  final List<Directory> folders = <Directory>[];

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  tearDown(() {
    mpLocator.thProjectController.closeProject();

    for (final Directory folder in folders) {
      folder.deleteSync(recursive: true);
    }

    folders.clear();
  });

  Future<TH2FileEditController> openDrawing(String folder, String name) async {
    await mpLocator.thProjectController.openProject(p.join(folder, 'thconfig'));

    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(filename: p.join(folder, name));

    await controller.load();

    return controller;
  }

  /// A cave with the lines [centreline] and a scrap with the lines [scrap].
  Future<TH2FileEditController> openCave({
    required List<String> centreline,
    required List<String> scrap,
    String options = '-projection plan -scale [10 1 m]',
  }) async {
    final Directory folder = Directory.systemTemp.createTempSync('walls');

    folders.add(folder);
    File(p.join(folder.path, 'thconfig')).writeAsStringSync('source a.th\n');
    File(p.join(folder.path, 'a.th')).writeAsStringSync(
      <String>[
        'survey a',
        'input a.th2',
        'centreline',
        ...centreline,
        'endcentreline',
        'endsurvey',
        '',
      ].join('\n'),
    );
    File(p.join(folder.path, 'a.th2')).writeAsStringSync(
      <String>[
        'encoding utf-8',
        'scrap s $options',
        ...scrap,
        'endscrap',
        '',
      ].join('\n'),
    );

    return openDrawing(folder.path, 'a.th2');
  }

  MPWallSuggestion suggestionOf(TH2FileEditController controller) {
    if (!controller.suggestedWallsController.isShowing) {
      controller.suggestedWallsController.toggle();
    }

    return controller.suggestedWallsController.suggestion!;
  }

  /// Rounded, to compare them.
  List<List<(double, double)>> wallsOf(MPWallSuggestion suggestion) =>
      <List<(double, double)>>[
        for (final MPSuggestedWall wall in suggestion.walls)
          <(double, double)>[
            for (final Offset point in wall.points)
              (
                (point.dx * 10).roundToDouble() / 10 + 0.0,
                (point.dy * 10).roundToDouble() / 10 + 0.0,
              ),
          ],
      ];

  group('the walls of a passage', () {
    test('go at the distances to the left and the right, with the passage on '
        'their left, and are open at its ends', () async {
      final MPWallSuggestion suggestion = suggestionOf(
        await openCave(
          centreline: <String>[
            'data normal from to tape compass clino left right up down',
            '1 2 10 90 0 1 2 5 5',
            '2 3 10 90 0 [1.5 3] [2.5 4] 5 5',
          ],
          scrap: _straightStations,
        ),
      );

      expect(
        wallsOf(suggestion),
        unorderedEquals(<List<(double, double)>>[
          <(double, double)>[(0, -20), (100, -25), (200, -40)],
          <(double, double)>[(200, 30), (100, 15), (0, 10)],
        ]),
      );
      expect(
        suggestion.walls.any((MPSuggestedWall wall) => wall.isClosed),
        isFalse,
      );
      expect(suggestion.stationCount, 3);
      expect(suggestion.measuredStationCount, 3);
      expect(suggestion.hasWalls, isFalse);
    });

    test('are the same with interleaved data and with a table of the '
        'dimensions', () async {
      const List<List<(double, double)>> expected = <List<(double, double)>>[
        <(double, double)>[(0, -20), (100, -20), (200, -40)],
        <(double, double)>[(200, 30), (100, 10), (0, 10)],
      ];

      for (final List<String> centreline in <List<String>>[
        <String>[
          'data normal station left right newline tape compass clino',
          '1 1 2',
          '10 90 0',
          '2 1 2',
          '10 90 0',
          '3 3 4',
        ],
        <String>[
          'data normal from to tape compass clino',
          '1 2 10 90 0',
          '2 3 10 90 0',
          'units left right cm',
          'data dimensions station left right',
          '1 100 200',
          '2 100 200',
          '3 300 400',
        ],
      ]) {
        expect(
          wallsOf(
            suggestionOf(
              await openCave(centreline: centreline, scrap: _straightStations),
            ),
          ),
          unorderedEquals(expected),
          reason: centreline.first,
        );
        mpLocator.thProjectController.closeProject();
        mpLocator.mpGeneralController.reset();
      }
    });

    test('where nothing was measured are as far as at the stations '
        'around', () async {
      final MPWallSuggestion suggestion = suggestionOf(
        await openCave(
          centreline: <String>[
            'data normal from to tape compass clino left right',
            '1 2 10 90 0 1 1',
            '2 3 10 90 0 - -',
            '3 4 10 90 0 [3 3] [3 3]',
          ],
          scrap: <String>[..._straightStations, 'point 300 0 station -name 4'],
        ),
      );

      expect(
        wallsOf(suggestion),
        unorderedEquals(<List<(double, double)>>[
          <(double, double)>[(0, -10), (100, -20), (200, -30), (300, -30)],
          <(double, double)>[(300, 30), (200, 30), (100, 20), (0, 10)],
        ]),
      );
      expect(suggestion.measuredStationCount, 3);
    });

    test('go by the splay shots, which close the end where there are some '
        'ahead', () async {
      final MPWallSuggestion suggestion = suggestionOf(
        await openCave(
          centreline: <String>[
            'data normal from to tape compass clino',
            '1 2 10 90 0',
            '1 . 1 0 0',
            '1 . 2 180 0',
            '2 . 1.5 0 0',
            '2 . 2.5 180 0',
            '2 . 4 90 0',

            /// Up, it says nothing about the walls.
            '2 . 9 45 80',
          ],
          scrap: _straightStations.sublist(0, 2),
        ),
      );

      expect(wallsOf(suggestion), <List<(double, double)>>[
        <(double, double)>[(0, -20), (100, -25), (140, 0), (100, 15), (0, 10)],
      ]);
    });

    test('in an elevation, are the roof and the floor', () async {
      final MPWallSuggestion suggestion = suggestionOf(
        await openCave(
          centreline: <String>[
            'data normal from to tape compass clino left right up down',
            '1 2 10 90 0 9 9 2 1',
            '2 3 10 90 0 [9 9] [9 9] [3 4] [1 2]',
          ],
          scrap: _straightStations,
          options: '-projection extended -scale [10 1 m]',
        ),
      );

      expect(
        wallsOf(suggestion),
        unorderedEquals(<List<(double, double)>>[
          <(double, double)>[(0, -10), (100, -10), (200, -20)],
          <(double, double)>[(200, 40), (100, 30), (0, 20)],
        ]),
      );
    });

    test('follow a drawing that is turned, or mirrored', () async {
      const List<String> centreline = <String>[
        'data normal from to tape compass clino left right',
        '1 2 10 90 0 [1 1] [2 2]',
      ];

      /// To the south of the page.
      expect(
        wallsOf(
          suggestionOf(
            await openCave(
              centreline: centreline,
              scrap: <String>[
                'point 0 0 station -name 1',
                'point 0 -100 station -name 2',
              ],
            ),
          ),
        ),
        unorderedEquals(<List<(double, double)>>[
          <(double, double)>[(-20, 0), (-20, -100)],
          <(double, double)>[(10, -100), (10, 0)],
        ]),
      );
      mpLocator.thProjectController.closeProject();
      mpLocator.mpGeneralController.reset();

      /// Left is down on the page, and the passage still on the left of the
      /// line.
      expect(
        wallsOf(
          suggestionOf(
            await openCave(
              centreline: centreline,
              scrap: _straightStations.sublist(0, 2),
              options: '-projection plan -scale [10 1 m] -flip vertical',
            ),
          ),
        ),
        unorderedEquals(<List<(double, double)>>[
          <(double, double)>[(100, 20), (0, 20)],
          <(double, double)>[(0, -10), (100, -10)],
        ]),
      );
    });
  });

  test('are found when the survey is one of several of the project, without '
      'a shot between them', () async {
    final Directory folder = Directory.systemTemp.createTempSync('walls');

    folders.add(folder);
    File(p.join(folder.path, 'thconfig')).writeAsStringSync('source all.th\n');
    File(p.join(folder.path, 'all.th')).writeAsStringSync(
      'survey other\ncentreline\ndata normal from to tape compass clino\n'
      '1 2 30 45 0\nendcentreline\nendsurvey\ninput passage/passage.th\n',
    );
    Directory(p.join(folder.path, 'passage')).createSync();

    for (final String name in <String>['passage.th', 'passage.th2']) {
      File(THTestAux.testPath('suggested_walls/$name'))
          .copySync(p.join(folder.path, 'passage', name));
    }

    expect(
      suggestionOf(
        await openDrawing(folder.path, p.join('passage', 'passage.th2')),
      ).walls,
      hasLength(2),
    );
  });

  group('a loop', () {
    List<String> square(double side) => <String>[
      'data normal from to tape compass clino left right',
      '1 2 $side 90 0 1 1',
      '2 3 $side 0 0 1 1',
      '3 4 $side 270 0 1 1',
      '4 1 $side 180 0 1 1',
    ];

    List<String> squareStations(int side) => <String>[
      'point 0 0 station -name 1',
      'point $side 0 station -name 2',
      'point $side $side station -name 3',
      'point 0 $side station -name 4',
    ];

    test('has a wall around it and one around its pillar', () async {
      final MPWallSuggestion suggestion = suggestionOf(
        await openCave(centreline: square(10), scrap: squareStations(100)),
      );
      final MPSuggestedWall inner = suggestion.walls.singleWhere(
        (MPSuggestedWall wall) => wall.isInner,
      );

      expect(suggestion.walls, hasLength(2));
      expect(
        suggestion.walls.every(
          (MPSuggestedWall wall) =>
              wall.isClosed && (wall.points.first == wall.points.last),
        ),
        isTrue,
      );

      for (final Offset point in inner.points) {
        expect(point.dx, anyOf(closeTo(10, 0.1), closeTo(90, 0.1)));
        expect(point.dy, anyOf(closeTo(10, 0.1), closeTo(90, 0.1)));
      }
    });

    test('has no pillar when the passages are wider than it', () async {
      final MPWallSuggestion suggestion = suggestionOf(
        await openCave(centreline: square(1.5), scrap: squareStations(15)),
      );

      expect(suggestion.walls.single.isInner, isFalse);
    });
  });

  test('without a project, stations or distances, it says what is '
      'missing', () async {
    const List<String> noDistances = <String>[
      'data normal from to tape compass clino',
      '1 2 10 90 0',
    ];
    TH2FileEditController controller = await openCave(
      centreline: noDistances,
      scrap: _straightStations,
    );

    MPNoSuggestedWallsReason? reasonOf() {
      suggestionOf(controller);

      return controller.suggestedWallsController.noWallsReason;
    }

    expect(reasonOf(), MPNoSuggestedWallsReason.noMeasurements);
    controller.suggestedWallsController.addWalls();
    expect(controller.hasUndo, isFalse);

    controller = await openCave(
      centreline: noDistances,
      scrap: <String>['point 0 0 stalactite'],
    );
    expect(reasonOf(), MPNoSuggestedWallsReason.noStations);

    mpLocator.thProjectController.closeProject();
    expect(
      controller.suggestedWallsController.noWallsReason,
      MPNoSuggestedWallsReason.noProject,
    );
  });

  group('in the demo passage', () {
    final String folder = THTestAux.testPath('suggested_walls');

    List<THLine> wallsIn(TH2FileEditController controller) => controller.th2File
        .getScraps()
        .first
        .getChildren(controller.th2File)
        .whereType<THLine>()
        .toList();

    test('the dimensions are read', () async {
      await openDrawing(folder, 'passage.th2');

      final MPSurveyMeasures measures =
          MPNeighboringScrapsController.projectNetwork.measures;

      expect(measures.dimensions, hasLength(8));
      expect(measures.dimensions.first.station, '1@passage');
      expect(measures.dimensions.first.ahead, '2@passage');
      expect(measures.dimensions.first.left, 1.2);
      expect(measures.dimensions.first.down, 1);
    });

    testWidgets('Shift+G shows the walls, and the button adds them in one step '
        'to undo', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final TH2FileEditController controller = (await tester.runAsync(
        () => openDrawing(folder, 'passage.th2'),
      ))!;

      await tester.pumpWidget(
        buildTH2FileTabsPageTestApp(th2FileEditController: controller),
      );
      await tester.pumpAndSettle();

      Future<void> pressShiftG() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
      }

      final Finder card = find.byKey(
        const ValueKey<String>('MPSuggestedWallsCard'),
      );
      final Finder add = find.byKey(
        const ValueKey<String>('MPSuggestedWallsAdd'),
      );

      expect(card, findsNothing);
      await pressShiftG();
      expect(card, findsOneWidget);
      expect(
        find.text('2 walls suggested, with measurements at 8 of 8 stations.'),
        findsOneWidget,
      );
      expect(wallsIn(controller), isEmpty);
      await tester.tap(
        find.byKey(const ValueKey<String>('MPSuggestedWallsCancel')),
      );
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(controller.hasUndo, isFalse);

      /// One of the two cards at a time.
      await pressShiftG();
      controller.toggleMeasuring();
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(controller.isMeasuring, isTrue);
      await pressShiftG();
      expect(card, findsOneWidget);
      expect(controller.isMeasuring, isFalse);
      await pressShiftG();

      await pressShiftG();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(card, findsNothing);

      final List<THLine> walls = wallsIn(controller);

      expect(walls, hasLength(2));
      expect(
        walls.every((THLine line) => line.lineType == THLineType.wall),
        isTrue,
      );
      expect(
        walls.where(
          (THLine line) =>
              (line.getOption(
                THCommandOptionType.outline,
              ) as THOutlineCommandOption?)?.choice ==
              THOptionChoicesOutlineType.inChoice,
        ),
        hasLength(1),
      );

      /// What Mapiah checks of any scrap: no crossings and no gaps.
      expect(controller.wallCheckController.wallCheck.problems, isEmpty);

      await pressShiftG();
      expect(find.text('This scrap already has walls.'), findsOneWidget);
      await pressShiftG();

      controller.undo();
      await tester.pumpAndSettle();
      expect(wallsIn(controller), isEmpty);
      expect(controller.hasUndo, isFalse);
      controller.redo();
      await tester.pumpAndSettle();
      expect(wallsIn(controller), hasLength(2));
      expect(tester.takeException(), isNull);
    });
  });
}
