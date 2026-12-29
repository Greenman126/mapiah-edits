// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_wall_check_aux.dart';
import 'package:mapiah/src/controllers/mp_settings_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/painters/mp_wall_warnings_painter.dart';
import 'package:mapiah/src/painters/th_elements_painter.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:material_ui/material_ui.dart';

import 'th2_file_tabs_page_test_aux.dart';
import 'th_test_aux.dart';

const String _crossedWalls = '''
line wall
  0 0
  200 200
endline
line wall
  0 200
  200 0
endline
''';

/// Closed but for 20 cm.
const String _roomWithGap = '''
line wall
  400 0
  600 0
  600 200
  400 200
  400 20
endline
''';

const String _passage = '''
line wall
  0 0
  200 0
endline
line wall
  0 100
  200 100
endline
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final MPLocator mpLocator = MPLocator();
  final AppLocalizationsEn loc = AppLocalizationsEn();

  MPSettingsController settings() => mpLocator.mpSettingsController;

  setUp(() async {
    THTestAux.ensureTestEnvironment();
    mpLocator.appLocalizations = loc;
    mpLocator.mpGeneralController.reset();
    await settings().initialized;
    settings().resetBool(MPSettingID.TH2Edit_ShowWallWarnings);
  });

  tearDown(() => settings().resetBool(MPSettingID.TH2Edit_ShowWallWarnings));

  Future<TH2FileEditController> pumpEditor(
    WidgetTester tester,
    String content,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(
          filename: '/tmp/mapiah-t4311.th2',
          fileBytes: Uint8List.fromList(
            utf8.encode(
              'encoding utf-8\nscrap s1 -scale [1 0.01 m]\n$content\n'
              'endscrap\nscrap s2\nendscrap\n',
            ),
          ),
        );

    await tester.runAsync(() async {
      await controller.load();
    });
    await tester.pumpWidget(
      buildTH2FileTabsPageTestApp(th2FileEditController: controller),
    );
    await tester.pumpAndSettle();
    controller.zoomOneToOne();
    controller.setActiveScrap(controller.th2File.mpIDByTHID('s1')!);
    await tester.pumpAndSettle();

    return controller;
  }

  /// The checks drawn on the canvas, also in the loupe.
  Iterable<MPWallCheck> drawnChecks(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((CustomPaint paint) => paint.painter)
      .whereType<THElementsPainter>()
      .expand((THElementsPainter painter) => painter.painters)
      .whereType<MPWallWarningsPainter>()
      .map((MPWallWarningsPainter painter) => painter.wallCheck);

  testWidgets('a passage has its openings marked, and no warning', (
    WidgetTester tester,
  ) async {
    await pumpEditor(tester, _passage);

    expect(drawnChecks(tester), isNotEmpty);
    expect(drawnChecks(tester).first.openings, hasLength(2));
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
  });

  testWidgets('a click on the count goes from one warning to the next', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await pumpEditor(
      tester,
      '$_crossedWalls$_roomWithGap',
    );
    final List<MPWallProblem> problems =
        controller.wallCheckController.wallCheck.problems;
    final Finder button = find.byTooltip(
      loc.th2FileEditPageWallWarnings(problems.length),
    );

    expect(problems.length, greaterThan(1));

    for (final int index in <int>[
      for (int i = 0; i <= problems.length; i++) i % problems.length,
    ]) {
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        controller.statusBarMessage,
        startsWith('Wall warning ${index + 1} of ${problems.length}: '),
      );
      expect(
        (controller.offsetScreenToCanvas(
                  controller.screenSize.center(Offset.zero),
                ) -
                problems[index].position)
            .distance,
        lessThan(1),
      );
    }
  });

  testWidgets('Shift+W and the setting turn the warnings off and on', (
    WidgetTester tester,
  ) async {
    await pumpEditor(tester, _crossedWalls);

    for (final bool isOn in <bool>[true, false, true]) {
      expect(drawnChecks(tester).isNotEmpty, isOn);
      expect(
        find.byIcon(Icons.warning_amber_rounded),
        isOn ? findsOneWidget : findsNothing,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(
        settings().getBoolWithDefault(MPSettingID.TH2Edit_ShowWallWarnings),
        !isOn,
      );
    }
  });

  testWidgets('only the active scrap has warnings', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await pumpEditor(
      tester,
      _crossedWalls,
    );

    controller.setActiveScrap(controller.th2File.mpIDByTHID('s2')!);
    await tester.pumpAndSettle();
    expect(drawnChecks(tester), isEmpty);
  });

  testWidgets('the warnings follow the wall being drawn, and undo', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await pumpEditor(tester, '');
    MPWallCheck wallCheck() => controller.wallCheckController.wallCheck;

    controller.elementEditController.setUsedLineType(
      lineType: THLineType.wall.name,
      lineSubtype: '',
    );
    controller.stateController.setState(MPTH2FileEditStateType.addLine);
    await tester.pumpAndSettle();

    final Offset center = tester.getCenter(
      find.byKey(controller.getTH2FileWidgetGlobalKey()),
    );

    for (final Offset point in const <Offset>[
      Offset(-100, -100),
      Offset(100, 100),
      Offset(100, -100),
    ]) {
      await tester.tapAt(center + point);
      await tester.pumpAndSettle();
      expect(wallCheck().isEmpty, isTrue);
    }

    await tester.tapAt(center + const Offset(-100, 100));
    await tester.pumpAndSettle();
    expect(controller.th2File.getLines().single.lineType, THLineType.wall);
    expect(wallCheck().problems.single.kind, MPWallProblemKind.crossing);
    expect(wallCheck().openings, isEmpty);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(wallCheck().problems, hasLength(1));
    expect(wallCheck().openings, hasLength(1));

    while (controller.hasUndo) {
      controller.undo();
      await tester.pumpAndSettle();
    }
    expect(wallCheck().isEmpty, isTrue);
  });
}
