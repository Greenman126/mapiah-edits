// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/measuring/mp_measure_texts.dart';
import 'package:mapiah/src/measuring/mp_scrap_ruler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'th2_file_tabs_page_test_aux.dart';
import 'th_test_aux.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '/tmp';
}

/// The measuring tool: what it measures and how it is used.
void main() {
  THTestAux.ensureTestEnvironment();
  PathProviderPlatform.instance = _FakePathProviderPlatform();

  final MPLocator mpLocator = MPLocator();
  late Directory folder;

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    MPTextToUser.initialize();
    mpLocator.mpGeneralController.reset();
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_EnableSnap,
      false,
    );
    folder = Directory.systemTemp.createTempSync('mapiah_measure');
  });

  tearDown(() {
    mpLocator.mpSettingsController.resetBool(MPSettingID.TH2Edit_EnableSnap);
    THTestAux.deleteTempDirectory(folder);
  });

  /// A drawing with one scrap, with [options].
  Future<TH2FileEditController> load(
    WidgetTester tester,
    String options,
  ) async {
    final File file = File(p.join(folder.path, 'drawing.th2'))
      ..writeAsStringSync('''
encoding utf-8
scrap s1 $options
line wall
  0 0
  400 0
  400 300
endline
endscrap
''');
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(filename: file.path);

    await tester.runAsync(controller.load);

    return controller;
  }

  MPScrapRuler rulerOf(TH2FileEditController controller) =>
      controller.measureController.ruler!;

  Future<TH2FileEditController> open(
    WidgetTester tester,
    String options,
  ) async {
    final TH2FileEditController controller = await load(tester, options);

    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      buildTH2FileTabsPageTestApp(th2FileEditController: controller),
    );
    await tester.pumpAndSettle();

    return controller;
  }

  Offset onScreen(
    WidgetTester tester,
    TH2FileEditController controller,
    Offset canvasPosition,
  ) =>
      tester.getTopLeft(find.byKey(controller.getTH2FileWidgetGlobalKey())) +
      controller.offsetCanvasToScreen(canvasPosition);

  testWidgets('a scale of one number gives lengths, and north is up', (
    WidgetTester tester,
  ) async {
    final MPScrapRuler ruler = rulerOf(await load(tester, '-scale [0.1 m]'));

    expect(ruler.isTurnKnown, isFalse);
    expect(ruler.lengthPerPoint, closeTo(0.1, 1e-9));

    final MPScrapMeasurement east = ruler.measure(
      Offset.zero,
      const Offset(50, 0),
    );

    expect(east.length, closeTo(5, 1e-9));
    expect(east.bearing, closeTo(90, 1e-9));
    expect(
      ruler.measure(Offset.zero, const Offset(-1, 0)).bearing,
      closeTo(270, 1e-9),
    );
    expect(
      ruler.measure(Offset.zero, const Offset(0, -1)).bearing,
      closeTo(180, 1e-9),
    );
    expect(
      MPMeasureTexts.readout(<MPScrapMeasurement>[east], ruler: ruler),
      '5.00 m, bearing 90°\nIf north is up in this drawing.',
    );
  });

  testWidgets('a scale of two places turns the bearings, as in the sample '
      'cave of Therion', (WidgetTester tester) async {
    final MPScrapRuler ruler = rulerOf(
      await load(tester, '-scale [295 203 995 207.5 0 0 0 -36 m]'),
    );

    expect(ruler.isTurnKnown, isTrue);

    /// The shot 0-1 of `rabbit.th`: 200 grads, 6.4 m and 5 grads down, drawn
    /// from the station 0 to the station 1.
    final MPScrapMeasurement shot = ruler.measure(
      const Offset(646, 517),
      const Offset(773.5, 517),
    );

    expect(shot.bearing, closeTo(180, 1));
    expect(shot.length, closeTo(6.4, 0.2));
  });

  testWidgets('an elevation gives the slope, also when it is flipped', (
    WidgetTester tester,
  ) async {
    final MPScrapRuler ruler = rulerOf(
      await load(tester, '-projection extended -flip horizontal -scale [1 m]'),
    );
    final MPScrapMeasurement measurement = ruler.measure(
      Offset.zero,
      const Offset(30, -40),
    );

    expect(measurement.vector, const Offset(-30, -40));
    expect(measurement.inclination, closeTo(-53.13, 0.01));
    expect(
      MPMeasureTexts.readout(<MPScrapMeasurement>[measurement], ruler: ruler),
      '50.0 m, slope -53°\nAcross 30.0 m, up or down 40.0 m',
    );
  });

  testWidgets('without a scale it measures in points, and says so', (
    WidgetTester tester,
  ) async {
    final MPScrapRuler ruler = rulerOf(await load(tester, ''));

    expect(
      MPMeasureTexts.readout(<MPScrapMeasurement>[
        ruler.measure(Offset.zero, const Offset(3, 4)),
      ], ruler: ruler),
      '5.00 points, bearing 37°\nThis scrap has no scale.',
    );
  });

  testWidgets('a drag measures and taps go on, without changing the drawing', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      '-scale [0.1 m]',
    );
    final int revision = controller.modelRevision;

    await tester.tap(find.byIcon(Icons.straighten));
    await tester.pumpAndSettle();
    expect(controller.isMeasuring, isTrue);
    expect(controller.isSelectMode, isFalse);
    expect(
      find.text(mpLocator.appLocalizations.mpMeasureHint),
      findsNWidgets(2),
    );

    final TestGesture gesture = await tester.startGesture(
      onScreen(tester, controller, const Offset(100, 100)),
    );

    await gesture.moveTo(onScreen(tester, controller, const Offset(150, 100)));
    await gesture.moveTo(onScreen(tester, controller, const Offset(200, 100)));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.measureController.measurements, hasLength(1));
    expect(
      controller.measureController.measurements.single.length,
      closeTo(10, 0.2),
    );
    expect(find.textContaining('10.0 m, bearing 90°'), findsOneWidget);

    await tester.tapAt(onScreen(tester, controller, const Offset(200, 200)));
    await tester.pumpAndSettle();
    expect(controller.measureController.measurements, hasLength(2));
    expect(find.textContaining('All together: 20.0 m'), findsOneWidget);
    expect(controller.modelRevision, revision);
    expect(controller.hasUndo, isFalse);

    await tester.tap(find.byKey(const ValueKey<String>('MPMeasureClear')));
    await tester.pumpAndSettle();
    expect(controller.measureController.points, isEmpty);
    expect(controller.isMeasuring, isTrue);
  });

  testWidgets('Shift+M turns it on and off, and Esc clears before it leaves', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(tester, '');

    Future<void> pressShiftM() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    await pressShiftM();
    expect(controller.isMeasuring, isTrue);
    await tester.tapAt(onScreen(tester, controller, const Offset(100, 100)));
    await tester.pumpAndSettle();
    expect(controller.measureController.points, hasLength(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.measureController.points, isEmpty);
    expect(controller.isMeasuring, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.isMeasuring, isFalse);

    await pressShiftM();
    await pressShiftM();
    expect(controller.isMeasuring, isFalse);
    expect(controller.isSelectMode, isTrue);
  });
}
