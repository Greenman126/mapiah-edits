// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'th2_file_tabs_page_test_aux.dart';
import 'th_test_aux.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '/tmp';
}

/// The totals of the active scrap and the card that shows them.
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
      MPScrapTotalsController.settingID,
      true,
    );
    folder = Directory.systemTemp.createTempSync('mapiah_totals');
  });

  tearDown(() {
    mpLocator.mpSettingsController.resetBool(MPScrapTotalsController.settingID);
    THTestAux.deleteTempDirectory(folder);
  });

  Future<TH2FileEditController> load(
    WidgetTester tester,
    String content, {
    String options = '-scale [0.1 m]',
  }) async {
    final File file = File(p.join(folder.path, 'drawing.th2'))
      ..writeAsStringSync(
        'encoding utf-8\nscrap s1 $options\n${content.trim()}\nendscrap\n',
      );
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(filename: file.path);

    await tester.runAsync(controller.load);

    return controller;
  }

  MPScrapTotals totalsOf(TH2FileEditController controller) =>
      controller.scrapTotalsController.totals!;

  const String room = '''
line wall
  0 0
  400 0
  400 300
  0 300
  0 0
endline
''';

  testWidgets('a closed room, with a pillar taken out', (
    WidgetTester tester,
  ) async {
    final MPScrapTotals totals = totalsOf(
      await load(tester, '''
$room
line wall -outline in
  100 100
  200 100
  200 200
  100 200
  100 100
endline
point 10 10 station -name 1
point 20 20 blocks
'''),
    );

    /// 40 m x 30 m without 10 m x 10 m.
    expect(totals.area, closeTo(1100, 1e-6));
    expect(totals.wallLength, closeTo(180, 1e-6));
    expect(totals.unit, THLengthUnitType.meter);
    expect(totals.isPlan, isTrue);
    expect(totals.stationCount, 1);
    expect(totals.pointCount, 2);
    expect(totals.lineCount, 2);
    expect(totals.areaCount, 0);
  });

  testWidgets('two open walls are closed as Therion does, far from the '
      'origin too', (WidgetTester tester) async {
    final MPScrapTotals totals = totalsOf(
      await load(tester, '''
line wall
  1000000 1000000
  1000400 1000000
endline
line wall
  1000400 1000100
  1000000 1000100
endline
'''),
    );

    expect(totals.area, closeTo(400, 1e-3));
    expect(totals.wallLength, closeTo(80, 1e-6));
  });

  testWidgets('a round wall made of curves', (WidgetTester tester) async {
    const double k = 55.2284749831;
    final MPScrapTotals totals = totalsOf(
      await load(tester, '''
line wall
  100 0
  100 $k $k 100 0 100
  -$k 100 -100 $k -100 0
  -100 -$k -$k -100 0 -100
  $k -100 100 -$k 100 0
endline
'''),
    );

    expect(totals.area, closeTo(math.pi * 100, 0.1));
    expect(totals.wallLength, closeTo(2 * math.pi * 10, 0.05));
  });

  testWidgets('invisible parts of a wall count for the area only', (
    WidgetTester tester,
  ) async {
    final MPScrapTotals totals = totalsOf(
      await load(tester, '''
line wall
  0 0
  400 0
  subtype invisible
  400 300
  subtype bedrock
  0 300
  0 0
endline
'''),
    );

    expect(totals.area, closeTo(1200, 1e-6));
    expect(totals.wallLength, closeTo(110, 1e-6));
  });

  testWidgets('no walls, and no scale', (WidgetTester tester) async {
    final MPScrapTotals totals = totalsOf(
      await load(
        tester,
        'line border\n  0 0\n  10 0\nendline',
        options: '-projection extended',
      ),
    );

    expect(totals.area, isNull);
    expect(totals.wallLength, 0);
    expect(totals.unit, isNull);
    expect(totals.isPlan, isFalse);
  });

  testWidgets('the card follows the drawing, and Shift+T and its button hide '
      'and show it', (WidgetTester tester) async {
    final TH2FileEditController controller = await load(tester, room);
    final Finder card = find.byKey(const ValueKey<String>('MPScrapTotalsCard'));

    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      buildTH2FileTabsPageTestApp(th2FileEditController: controller),
    );
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    expect(find.text('Floor area  1200 m²'), findsOneWidget);
    expect(find.text('Wall length  140 m'), findsOneWidget);

    controller.selectionController.selectAllElements();
    controller.selectionController.removeSelected();
    await tester.pumpAndSettle();
    expect(find.text('Floor area  no walls yet'), findsOneWidget);
    controller.undo();
    await tester.pumpAndSettle();
    expect(find.text('Floor area  1200 m²'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('MPScrapTotalsClose')));
    await tester.pumpAndSettle();
    expect(card, findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);

    await tester.tap(find.byIcon(Icons.functions));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });
}
