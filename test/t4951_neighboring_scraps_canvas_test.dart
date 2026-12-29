// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_finder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path/path.dart' as p;

import 'th2_file_tabs_page_test_aux.dart';
import 'th_test_aux.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '/tmp';
}

/// The neighboring scraps on the canvas: their setting, and what makes them
/// change.
void main() {
  THTestAux.ensureTestEnvironment();
  PathProviderPlatform.instance = _FakePathProviderPlatform();

  final MPLocator mpLocator = MPLocator();

  const MPSettingID settingID = MPSettingID.TH2Edit_ShowNeighboringScraps;

  bool isOn() => mpLocator.mpSettingsController.getBoolWithDefault(settingID);

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
    mpLocator.mpSettingsController.resetBool(settingID);
  });

  tearDown(() {
    mpLocator.mpSettingsController.resetBool(settingID);
    mpLocator.thProjectController.closeProject();
  });

  THScrap scrapOf(TH2FileEditController controller, String thID) => controller
      .th2File
      .getScraps()
      .firstWhere((THScrap scrap) => scrap.thID == thID);

  THLine lineOf(TH2FileEditController controller, String thID) =>
      controller.th2File.elementByMPID(controller.th2File.mpIDByTHID(thID)!)
          as THLine;

  Map<String, MPNeighboringScrap> neighborsOf(
    TH2FileEditController controller,
  ) => <String, MPNeighboringScrap>{
    for (final MPNeighboringScrap neighbor
        in controller.neighboringScrapsController.neighbors)
      neighbor.sketch.scrap.thID: neighbor,
  };

  /// Reads the files the canvas asked for, which are real reads.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }
  }

  /// Opens the scrap `up2` of the cave `plan` of `t4950`.
  Future<TH2FileEditController> openCave(WidgetTester tester) async {
    final String folder = THTestAux.testPath('neighboring_scraps/plan');

    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => mpLocator.thProjectController.openProject('$folder/thconfig'),
    );

    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(filename: '$folder/upper.th2');

    await tester.runAsync(controller.load);
    await tester.pumpWidget(
      buildTH2FileTabsPageTestApp(th2FileEditController: controller),
    );
    await tester.pumpAndSettle();
    controller.setActiveScrap(scrapOf(controller, 'up2').mpID);
    await tester.pumpAndSettle();

    return controller;
  }

  final Finder layer = find.byKey(const ValueKey<String>('neighboringScraps'));

  testWidgets('they are off by default, and Shift+N and the button show and '
      'hide them', (WidgetTester tester) async {
    final TH2FileEditController controller = await openCave(tester);
    final Finder button = find.byWidgetPredicate(
      (Widget widget) =>
          (widget is FloatingActionButton) &&
          widget.heroTag.toString().endsWith('_toggle_neighboring_scraps'),
    );

    Future<void> pressShiftN() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await settle(tester);
    }

    expect(isOn(), isFalse);
    expect(neighborsOf(controller), isEmpty);
    expect(layer, findsNothing);

    await pressShiftN();
    expect(isOn(), isTrue);

    /// On the canvas and in the loupe.
    expect(layer, findsNWidgets(2));

    /// One of the same file and one of another, which wasn't open.
    expect(
      neighborsOf(controller).keys,
      unorderedEquals(<String>['up1', 'low']),
    );

    await tester.tap(button);
    await settle(tester);
    expect(isOn(), isFalse);
    expect(layer, findsNothing);

    await tester.tap(button);
    await settle(tester);
    expect(neighborsOf(controller), hasLength(2));
  });

  testWidgets('a scrap of the same file is drawn only once, and not at all '
      'when it is hidden', (WidgetTester tester) async {
    final TH2FileEditController controller = await openCave(tester);
    final int neighborMPID = scrapOf(controller, 'up1').mpID;

    int inactivePainters() => controller
        .baseLayersRecordingAux
        .imagesAndInactiveScrapsRecording
        .painters
        .length;
    int neighborPainters() =>
        controller.neighboringScrapsController.recording?.painters.length ?? 0;

    expect(inactivePainters(), greaterThan(0));
    mpLocator.mpSettingsController.setBool(settingID, true);
    await settle(tester);
    expect(inactivePainters(), 0);

    final int both = neighborPainters();

    controller.hideElementController.toggleScrapVisibility(neighborMPID);
    await settle(tester);
    expect(inactivePainters(), 0);
    expect(neighborPainters(), inExclusiveRange(0, both));
  });

  testWidgets('they follow the changes of the joined points and of the other '
      'files', (WidgetTester tester) async {
    final TH2FileEditController controller = await openCave(tester);

    mpLocator.mpSettingsController.setBool(settingID, true);
    await settle(tester);

    /// The mark of `wl1` is joined to the end of `wu1`.
    const Offset joinedThere = Offset(-94.84, 73.4);

    void expectJoined() => expect(
      (neighborsOf(controller)['low']!.place(joinedThere) -
              lineOf(
                controller,
                'wu1',
              ).getLineSegments(controller.th2File).last.endPoint.coordinates)
          .distance,
      lessThan(1e-6),
    );

    expectJoined();
    controller.selectionController.setSelectedElements(<THElement>[
      lineOf(controller, 'wu1'),
    ], setState: true);
    await tester.pumpAndSettle();

    final Offset before = neighborsOf(controller)['low']!.place(joinedThere);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expectJoined();
    expect(neighborsOf(controller)['low']!.place(joinedThere), isNot(before));

    /// Undoing it puts them back.
    controller.undo();
    await tester.pumpAndSettle();
    expect(neighborsOf(controller)['low']!.place(joinedThere), before);

    /// A file that was closed is read again.
    mpLocator.mpGeneralController.removeFileController(
      filename: neighborsOf(controller)['low']!.sketch.key.filePath,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await settle(tester);
    expectJoined();
  });

  testWidgets('without a project, the scraps of the file are fitted by the '
      'ends of their lines', (WidgetTester tester) async {
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(
          filename: p.join(Directory.systemTemp.path, 'mapiah-t4951.th2'),
          fileBytes: Uint8List.fromList(
            utf8.encode(
              'encoding utf-8\n'
              'scrap a\n  line wall\n    0 0\n    10 0\n  endline\n'
              '  line wall\n    0 5\n    10 5\n  endline\nendscrap\n'
              'scrap b\n  line wall\n    10 0\n    20 1\n  endline\n'
              '  line wall\n    10 5\n    20 6\n  endline\nendscrap\n'
              'scrap c\n  line wall\n    40 0\n    50 1\n  endline\nendscrap\n',
            ),
          ),
        );

    await tester.runAsync(controller.load);
    controller.setActiveScrap(scrapOf(controller, 'a').mpID);
    mpLocator.mpSettingsController.setBool(settingID, true);

    final MPNeighboringScrap neighbor = neighborsOf(controller).values.single;

    expect(neighbor.sketch.scrap.thID, 'b');
    expect(
      (neighbor.place(const Offset(20, 1)) - const Offset(20, 1)).distance,
      lessThan(1e-6),
    );
  });
}
