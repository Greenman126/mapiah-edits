// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_repeated_thids_aux.dart';
import 'package:mapiah/src/auxiliary/th2_file_warning_aux.dart';
import 'package:mapiah/src/auxiliary/th2_text_apply_session.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:material_ui/material_ui.dart';

import 'auxiliary/th2_text_test_session.dart';
import 'th2_file_tabs_page_test_aux.dart';
import 'th2_text_apply_test_aux.dart';
import 'th2_text_mode_test_aux.dart';
import 'th_test_aux.dart';

/// Two scraps with the same ID, each with a line `l1` that is the border of
/// its own area, and a point with the ID of the lines.
const String _repeatedText =
    'encoding utf-8\n'
    'scrap s1\n'
    '  point 5 5 station -id l1\n'
    '  line wall -id l1\n'
    '    0 0\n'
    '    10 0\n'
    '    10 10\n'
    '  endline\n'
    '  area water\n'
    '    l1\n'
    '  endarea\n'
    'endscrap s1\n'
    'scrap s1\n'
    '  line border -id l1\n'
    '    100 100\n'
    '    110 100\n'
    '    110 110\n'
    '  endline\n'
    '  line wall -id free\n'
    '    200 100\n'
    '    210 100\n'
    '  endline\n'
    '  area clay\n'
    '    free\n'
    '    l1\n'
    '  endarea\n'
    'endscrap s1\n';

void main() {
  if (!THTestAux.ensureTestEnvironment()) {
    throw StateError('The test environment could not be initialized.');
  }

  final MPLocator mpLocator = MPLocator();

  setUp(() async {
    await TH2TextModeTestAux.setUp();
    mpLocator.mpGeneralController.reset();
  });

  tearDown(() {
    mpLocator.mpGeneralController.reset();
  });

  String textOf(TH2File file) => TH2FileWriter()
      .serializeWithLineMap(
        file,
        includeEmptyLines: true,
        useOriginalRepresentation: true,
      )
      .$1;

  String? idOf(THElement element) => MPCommandOptionAux.getID(element);

  THLine lineOf(TH2File file, int scrapIndex) => file
      .getScraps()
      .elementAt(scrapIndex)
      .childrenMPIDs
      .map(file.elementByMPID)
      .whereType<THLine>()
      .first;

  THArea areaOf(TH2File file, int scrapIndex) => file
      .getScraps()
      .elementAt(scrapIndex)
      .childrenMPIDs
      .map(file.elementByMPID)
      .whereType<THArea>()
      .first;

  group('a drawing with repeated IDs', () {
    test('opens, with everything it has and the same text', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        _repeatedText,
      );
      final TH2File file = controller.th2File;

      expect(controller.loadError, isNull);
      expect(controller.isBroken, isFalse);
      expect(file.getScraps(), hasLength(2));
      expect(file.getLines(), hasLength(3));
      expect(file.getAreas(), hasLength(2));
      expect(file.getPoints(), hasLength(1));
      expect(file.repeatedTHIDs, <String>['s1', 'l1']);
      expect(textOf(file), _repeatedText);
    });

    test('each area keeps the border line of its own scrap', () async {
      final TH2File file = (await TH2TextApplyTestAux.load(_repeatedText))
          .th2File;

      expect(areaOf(file, 0).getLineMPIDs(file), <int>[lineOf(file, 0).mpID]);
      expect(
        areaOf(file, 1).getLineMPIDs(file),
        contains(lineOf(file, 1).mpID),
      );
      expect(areaOf(file, 1).getLineMPIDs(file), hasLength(2));
    });

    test('has a warning on each line that repeats an ID', () async {
      final TH2File file = (await TH2TextApplyTestAux.load(_repeatedText))
          .th2File;
      final List<TH2FileWarning> warnings = TH2FileWarningAux.warningsOf(file);

      expect(
        warnings.map((TH2FileWarning warning) => warning.kind).toSet(),
        <TH2FileWarningKind>{TH2FileWarningKind.repeatedID},
      );
      expect(
        warnings.map((TH2FileWarning warning) => warning.sourceLine).toList(),
        unorderedEquals(<String>[
          'scrap s1',
          'point 5 5 station -id l1',
          'line wall -id l1',
          'scrap s1',
          'line border -id l1',
        ]),
      );
    });

    test('a file without repeated IDs has no such warning', () async {
      final TH2File file = (await TH2TextApplyTestAux.load(
        'encoding utf-8\nscrap s1\n  point 1 1 station -id p1\nendscrap\n',
      )).th2File;

      expect(file.repeatedTHIDs, isEmpty);
      expect(TH2FileWarningAux.warningsOf(file), isEmpty);
    });

    test('keeps working when elements with the ID come and go', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        _repeatedText,
      );
      final TH2File file = controller.th2File;
      final THLine first = lineOf(file, 0);
      final THLine second = lineOf(file, 1);

      controller.selectionController.setSelectedElements(<THElement>[second]);
      controller.selectionController.removeSelected();

      expect(file.hasElementByMPID(second.mpID), isFalse);
      expect(areaOf(file, 0).getLineMPIDs(file), <int>[first.mpID]);
      expect(areaOf(file, 1).getLineMPIDs(file), hasLength(1));

      controller.undo();

      expect(textOf(file), _repeatedText);
      expect(areaOf(file, 1).getLineMPIDs(file), contains(second.mpID));
      expect(file.repeatedTHIDs, unorderedEquals(<String>['s1', 'l1']));
    });
  });

  group('fixing', () {
    test('the first element of each ID keeps it, as suggested', () async {
      final TH2File file = (await TH2TextApplyTestAux.load(_repeatedText))
          .th2File;
      final Map<int, String> suggested = MPRepeatedTHIDsAux.suggestions(file);

      expect(suggested, <int, String>{
        file.getScraps().first.mpID: 's1',
        file.getScraps().last.mpID: 's1-1',
        file.getPoints().single.mpID: 'l1',
        lineOf(file, 0).mpID: 'l1-1',
        lineOf(file, 1).mpID: 'l1-2',
      });
      expect(MPRepeatedTHIDsAux.problems(file, suggested), isEmpty);
    });

    test('a suggestion is never an ID the file has', () async {
      final TH2File file = (await TH2TextApplyTestAux.load(
        'encoding utf-8\n'
        'scrap s1\n'
        '  point 1 1 station -id p\n'
        '  point 2 2 station -id p\n'
        '  point 3 3 station -id p-1\n'
        '  point 4 4 station -id p-1\n'
        'endscrap\n',
      )).th2File;
      final Map<int, String> suggested = MPRepeatedTHIDsAux.suggestions(file);

      expect(suggested.values, <String>['p', 'p-2', 'p-1', 'p-1-1']);
    });

    test('is one undo step, and the areas follow their lines', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        _repeatedText,
      );
      final TH2File file = controller.th2File;
      final int firstLineMPID = lineOf(file, 0).mpID;
      final int secondLineMPID = lineOf(file, 1).mpID;

      controller.elementEditController.prepareFixRepeatedTHIDs(
        MPRepeatedTHIDsAux.suggestions(file),
      );

      expect(file.repeatedTHIDs, isEmpty);
      expect(TH2FileWarningAux.warningsOf(file), isEmpty);
      expect(controller.undoRedoController.undoCount, 1);
      expect(areaOf(file, 0).getLineMPIDs(file), <int>[firstLineMPID]);
      expect(areaOf(file, 1).getLineMPIDs(file), contains(secondLineMPID));

      final String fixedText = textOf(file);

      expect(fixedText, contains('point 5 5 station -id l1\n'));
      expect(fixedText, contains('endscrap s1-1'));
      expect(
        fixedText.split('\n').map((String line) => line.trim()),
        containsAllInOrder(<String>['area water', 'l1-1', 'endarea']),
      );
      expect(
        fixedText.split('\n').map((String line) => line.trim()),
        containsAllInOrder(<String>['area clay', 'free', 'l1-2', 'endarea']),
      );

      /// What was fixed is what a new load reads.
      final TH2File reloaded = (await TH2TextApplyTestAux.load(
        fixedText,
        filename: '/tmp/t4270_reloaded.th2',
      )).th2File;

      expect(reloaded.repeatedTHIDs, isEmpty);
      expect(reloaded.getAreas(), hasLength(2));

      controller.undo();

      expect(textOf(file), _repeatedText);
      expect(areaOf(file, 0).getLineMPIDs(file), <int>[firstLineMPID]);
      expect(areaOf(file, 1).getLineMPIDs(file), contains(secondLineMPID));

      controller.redo();

      expect(textOf(file), fixedText);
      expect(file.repeatedTHIDs, isEmpty);
    });

    test('another element than the first one can keep the ID', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        _repeatedText,
      );
      final TH2File file = controller.th2File;

      controller.elementEditController.prepareFixRepeatedTHIDs(<int, String>{
        file.getScraps().first.mpID: 'upper',
        file.getScraps().last.mpID: 's1',
        file.getPoints().single.mpID: 'entrance',
        lineOf(file, 0).mpID: 'left',
        lineOf(file, 1).mpID: 'l1',
      });

      expect(file.repeatedTHIDs, isEmpty);
      expect(idOf(lineOf(file, 1)), 'l1');
      expect(areaOf(file, 0).getAreaBorderTHIDs(file).single.thID, 'left');
      expect(textOf(file), contains('endscrap upper'));
    });

    test('an ID that is taken, repeated or invalid changes nothing', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        _repeatedText,
      );
      final TH2File file = controller.th2File;
      final int secondLineMPID = lineOf(file, 1).mpID;

      for (final (String id, MPRepeatedTHIDProblem problem)
          in <(String, MPRepeatedTHIDProblem)>[
            ('free', MPRepeatedTHIDProblem.taken),
            ('s1', MPRepeatedTHIDProblem.taken),
            ('', MPRepeatedTHIDProblem.invalid),
            ('a b', MPRepeatedTHIDProblem.invalid),
          ]) {
        final Map<int, String> chosen = MPRepeatedTHIDsAux.suggestions(file)
          ..[secondLineMPID] = id;

        expect(
          MPRepeatedTHIDsAux.problems(file, chosen)[secondLineMPID],
          problem,
          reason: id,
        );

        controller.elementEditController.prepareFixRepeatedTHIDs(chosen);

        expect(textOf(file), _repeatedText, reason: id);
        expect(controller.undoRedoController.undoCount, 0, reason: id);
      }
    });
  });

  group('Mapiah itself repeats no ID', () {
    test('in a copy of elements that repeat one', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        _repeatedText,
      );
      final TH2File file = controller.th2File;

      controller.copyPasteController.duplicateScrap(
        file.getScraps().first.mpID,
      );

      final THScrap copy = file.getScraps().firstWhere(
        (THScrap scrap) => scrap.thID != 's1',
      );
      final List<THElement> children = copy.childrenMPIDs
          .map(file.elementByMPID)
          .toList();
      final THLine copiedLine = children.whereType<THLine>().single;

      expect(file.mpIDsByTHID('s1'), hasLength(2));
      expect(file.mpIDsByTHID('l1'), hasLength(3));
      expect(file.repeatedTHIDs, unorderedEquals(<String>['s1', 'l1']));
      expect(children.whereType<THArea>().single.getLineMPIDs(file), <int>[
        copiedLine.mpID,
      ]);
    });

    test('when an option gives an ID that another element has', () async {
      final TH2FileEditController controller = await TH2TextApplyTestAux.load(
        'encoding utf-8\n'
        'scrap s1\n'
        '  point 1 1 station -id p1\n'
        '  point 2 2 station -id p2\n'
        'endscrap\n',
      );
      final TH2File file = controller.th2File;
      final String text = textOf(file);

      controller.selectionController.setSelectedElements(<THElement>[
        file.elementByTHID('p2'),
      ]);
      controller.userInteractionController.prepareSetOption(
        option: THIDCommandOption.fromStringWithParentMPID(
          parentMPID: mpParentMPIDPlaceholder,
          thID: 'p1',
        ),
        optionType: THCommandOptionType.id,
      );

      expect(textOf(file), text);
      expect(file.repeatedTHIDs, isEmpty);
    });
  });

  test('text that repeats an ID is applied, with warnings', () async {
    final TH2FileEditController controller = await TH2TextApplyTestAux.load(
      'encoding utf-8\nscrap s1\nendscrap\n',
    );
    final TH2TextTestSession session = TH2TextTestSession.of(controller);

    session.content = _repeatedText;

    final TH2TextApplyResult result = await controller.applyTextContentGated(
      _repeatedText,
      session: session,
      lockBufferOnAccept: true,
    );

    expect(result, isNot(isA<TH2TextApplyRejected>()));
    expect(
      controller.th2File.repeatedTHIDs,
      unorderedEquals(<String>['s1', 'l1']),
    );
  });

  group('on screen', () {
    final Finder banner = find.byKey(
      const ValueKey<String>('MPRepeatedTHIDsBanner'),
    );
    final Finder fixButton = find.byKey(
      const ValueKey<String>('MPRepeatedTHIDsBannerFix'),
    );
    final Finder dialogFixButton = find.byKey(
      const ValueKey<String>('MPRepeatedTHIDsDialogFix'),
    );

    Future<TH2FileEditController> open(
      WidgetTester tester,
      String text, {
      Size size = const Size(1280, 720),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final TH2FileEditController controller = mpLocator.mpGeneralController
          .getTH2FileEditController(
            filename: '/tmp/t4270_screen.th2',
            fileBytes: Uint8List.fromList(utf8.encode(text)),
          );

      await tester.runAsync(controller.load);
      await tester.pumpWidget(
        buildTH2FileTabsPageTestApp(th2FileEditController: controller),
      );
      await tester.pumpAndSettle();

      return controller;
    }

    testWidgets('a drawing without repeated IDs has no banner', (
      WidgetTester tester,
    ) async {
      await open(tester, 'encoding utf-8\nscrap s1\nendscrap\n');

      expect(banner, findsNothing);
    });

    testWidgets('the banner opens the dialog, which fixes the IDs', (
      WidgetTester tester,
    ) async {
      final TH2FileEditController controller = await open(
        tester,
        _repeatedText,
      );
      final TH2File file = controller.th2File;
      final Finder secondLineField = find.byKey(
        ValueKey<String>('MPRepeatedTHIDsDialogID|${lineOf(file, 1).mpID}'),
      );

      expect(banner, findsOneWidget);

      await tester.tap(fixButton);
      await tester.pumpAndSettle();

      await tester.enterText(secondLineField, 'free');
      await tester.pump();

      expect(find.text('This ID is already in use.'), findsOneWidget);
      expect(
        tester.widget<ButtonStyleButton>(dialogFixButton).enabled,
        isFalse,
      );

      await tester.enterText(secondLineField, 'lower');
      await tester.pump();
      await tester.tap(dialogFixButton);
      await tester.pumpAndSettle();

      expect(dialogFixButton, findsNothing);
      expect(banner, findsNothing);
      expect(file.repeatedTHIDs, isEmpty);
      expect(idOf(lineOf(file, 1)), 'lower');

      controller.undo();
      await tester.pumpAndSettle();

      expect(banner, findsOneWidget);
    });

    testWidgets('an element can be shown from the dialog', (
      WidgetTester tester,
    ) async {
      final TH2FileEditController controller = await open(
        tester,
        _repeatedText,
      );
      final THLine line = lineOf(controller.th2File, 1);

      await tester.tap(fixButton);
      await tester.pumpAndSettle();

      final Finder show = find.byKey(
        ValueKey<String>('MPRepeatedTHIDsDialogShow|${line.mpID}'),
      );

      await tester.ensureVisible(show);
      await tester.tap(show);
      await tester.pumpAndSettle();

      expect(dialogFixButton, findsNothing);
      expect(controller.activeScrapID, line.parentMPID);
      expect(
        controller.selectionController.mpSelectedElementsLogical.keys,
        <int>[line.mpID],
      );
    });

    testWidgets('fits a phone, and the banner can be hidden', (
      WidgetTester tester,
    ) async {
      await open(tester, _repeatedText, size: const Size(360, 740));
      await tester.tap(fixButton);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(dialogFixButton, findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('MPRepeatedTHIDsDialogCancel')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('MPRepeatedTHIDsBannerHide')),
      );
      await tester.pumpAndSettle();

      expect(banner, findsNothing);
    });
  });
}
