// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/widgets/th2_file_widget.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_area_type.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_fr.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_pt.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_radial_layout.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_catalog.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_widgets.dart';
import 'package:mapiah/src/pages/th2_file_tabs_page.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:material_ui/material_ui.dart';

import 'th2_element_tree_test_aux.dart';
import 'th_test_aux.dart';

const String _drawing =
    'encoding utf-8\n'
    'scrap first -scale [0 0 400 0 0 0 10 0 m]\n'
    'line wall\n  0 0\n  400 0\n  400 300\nendline\n'
    'point 100 100 stalactite\n'
    'endscrap\n'
    'scrap second -scale [0 0 400 0 0 0 10 0 m]\n'
    'line pit\n  0 400\n  400 400\nendline\n'
    'endscrap\n';

/// Logical sizes, with the ratio of their pixels: what a window has on the
/// screens people use, whole or halved.
const Map<String, (Size, double)> _screens = <String, (Size, double)>{
  'small phone': (Size(320, 568), 2),
  'phone': (Size(390, 844), 3),
  'phone sideways': (Size(844, 390), 3),
  'small phone sideways': (Size(568, 320), 2),
  'tablet': (Size(768, 1024), 2),
  'tablet sideways': (Size(1180, 820), 2),
  'half of a laptop': (Size(683, 728), 1),
  'laptop 1366x768 at 125%': (Size(1093, 614), 1.25),
  'laptop 1366x768 at 150%': (Size(911, 512), 1.5),
  'laptop 1366x768': (Size(1366, 768), 1),
  'full HD at 150%': (Size(1280, 720), 1.5),
  'full HD': (Size(1920, 1080), 1),
  'ultrawide': (Size(3440, 1440), 1),
  '4K at 200%': (Size(1920, 1080), 2),
  '4K at 100%': (Size(3840, 2160), 1),
};

const List<MPInterfaceStyle> _newStyles = <MPInterfaceStyle>[
  MPInterfaceStyle.workbench,
  MPInterfaceStyle.sketchbook,
  MPInterfaceStyle.radial,
];

void main() {
  if (!THTestAux.ensureTestEnvironment()) {
    throw StateError('The test environment could not be initialized.');
  }

  final MPLocator locator = MPLocator();
  late TH2TreeTestProject project;

  setUp(() async {
    locator.appLocalizations = AppLocalizationsEn();
    await locator.mpSettingsController.initialized;
    MPTextToUser.initialize();
    locator.thProjectController.closeProject();
    locator.mpGeneralController.reset();
    locator.mpSettingsController.setBool(
      MPSettingID.Main_TelemetryConsent,
      false,
    );
    project = TH2TreeTestProject.create();
    project.write('a.th2', _drawing);
    addTearDown(project.delete);
    addTearDown(() {
      MPGuides.reset();
      MPInterfaceStyles.current = MPInterfaceStyle.classic;
      MPInterfaceStyles.userScale = 1;
      MPInterfaceStyles.isTouch = false;
      MPInterfaceStyles.isFingerDrawing = true;
      MPInterfaceStyles.isLeftHanded = false;
      MPStyleCommands.isFreehand = true;
    });
  });

  Future<TH2FileEditController> open(
    WidgetTester tester, {
    required MPInterfaceStyle style,
    Size size = const Size(1280, 800),
    double pixelRatio = 1,
    double textScale = 1,
    bool isTouch = false,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size * pixelRatio;
    tester.view.devicePixelRatio = pixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    MPInterfaceStyles.current = style;
    MPInterfaceStyles.isTouch = isTouch;

    final String path = project.pathOf('a.th2');

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: TH2FileTabsPage(th2FilePaths: <String>[path]),
      ),
    );
    await tester.pump();
    await settleTH2Load(tester, path);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    return locator.mpGeneralController.getTH2FileEditControllerIfExists(path)!;
  }

  Finder buttonOf(String id) => find.byWidgetPredicate(
    (Widget widget) => (widget is MPStyleButton) && (widget.command.id == id),
  );

  Rect pageRect(WidgetTester tester, TH2FileEditController controller) =>
      tester.getRect(find.byKey(controller.getTH2FileWidgetGlobalKey()));

  int lineCount(TH2FileEditController controller) =>
      controller.th2File.getLines().length;

  test('the catalog has every type once and only real ones', () {
    for (final (MPPLAType, List<String>) kind in <(MPPLAType, List<String>)>[
      (MPPLAType.line, THLineType.values.map((t) => t.name).toList()),
      (MPPLAType.point, THPointType.values.map((t) => t.name).toList()),
      (MPPLAType.area, THAreaType.values.map((t) => t.name).toList()),
    ]) {
      final List<MPPLATypeSubtype> symbols = <MPPLATypeSubtype>[
        for (final MPSymbolGroup group in MPSymbolCatalog.of(kind.$1))
          ...group.symbols,
      ];

      expect(symbols.toSet(), hasLength(symbols.length));
      expect(
        symbols.map((MPPLATypeSubtype symbol) => symbol.type).toSet(),
        kind.$2.toSet()..remove('unknown'),
      );
    }
    for (final MPPLATypeSubtype symbol in MPSymbolCatalog.all) {
      expect(MPSymbolCatalog.fromID(MPSymbolCatalog.idOf(symbol)), symbol);
      expect(MPSymbolCatalog.nameOf(symbol), isNot(contains('Subtype')));
    }
  });

  test('the sizes grow only where the screen has room for it', () {
    double scale(Size size, [double user = 1]) =>
        MPStyleMetrics.scaleFor(size, userScale: user);

    expect(scale(const Size(1280, 800)), 1);
    expect(scale(const Size(390, 844)), 1);
    expect(scale(const Size(390, 844), 2), closeTo(390 / 360, 0.001));
    expect(scale(const Size(3840, 2160)), 1.5);
    expect(scale(const Size(1280, 800), 1.5), 1.5);
    expect(scale(const Size(200, 200)), greaterThan(0));
  });

  for (final MPInterfaceStyle style in _newStyles) {
    for (final MapEntry<String, (Size, double)> screen in _screens.entries) {
      testWidgets('${style.name} fits: ${screen.key}', (
        WidgetTester tester,
      ) async {
        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: screen.value.$1,
          pixelRatio: screen.value.$2,
        );

        for (final (bool isTouch, double textScale, double userScale)
            in const <(bool, double, double)>[
              (false, 1, 1),
              (true, 1, 1),
              (true, 1.6, 1),
              (false, 1, 2),
            ]) {
          final String reason =
              'touch $isTouch, text $textScale, '
              'scale $userScale';

          MPInterfaceStyles.isTouch = isTouch;
          MPInterfaceStyles.userScale = userScale;
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull, reason: reason);

          final Rect page = pageRect(tester, controller);
          final Size window = screen.value.$1;
          final double share =
              (page.width * page.height) / (window.width * window.height);

          if ((textScale == 1) && (userScale == 1)) {
            expect(share, greaterThan(0.55), reason: reason);
          }

          if (isTouch) {
            for (final Element element
                in find.byType(MPStyleButton).evaluate()) {
              final MPStyleButton button = element.widget as MPStyleButton;
              final Size size = element.size!;

              if (button.command.id == 'closeTab') {
                continue;
              }
              expect(
                size.height,
                greaterThanOrEqualTo(47.9),
                reason: '${button.command.id}, $reason',
              );
              expect(
                size.width,
                greaterThanOrEqualTo(47.9),
                reason: '${button.command.id}, $reason',
              );
            }
          }

          /// With something selected and with a line half drawn too.
          await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
          controller.stateController.onButtonPressed(
            MPButtonType.selectAllElements,
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$reason, selected');
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
        }

        /// The panels fit too.
        for (final String panel in <String>['view', 'symbols']) {
          if (panel == 'view') {
            await tester.tap(
              find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
            );
          } else {
            await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: panel);
          expect(find.byType(ModalBarrier), findsWidgets);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
      });
    }

    testWidgets('${style.name}: a finger draws a line', (
      WidgetTester tester,
    ) async {
      final TH2FileEditController controller = await open(
        tester,
        style: style,
        size: const Size(390, 844),
        isTouch: true,
      );
      final int before = lineCount(controller);

      MPSymbolCatalog.use(controller, MPSymbolCatalog.fromID('line/pit')!);
      await tester.pump();

      final Offset start = pageRect(tester, controller).center;
      final TestGesture finger = await tester.startGesture(start);

      for (int i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(8, 5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await tester.pump();
      expect(lineCount(controller), before + 1);
      expect(controller.th2File.getLines().last.lineType, THLineType.pit);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${style.name}: two fingers zoom around the point between them '
        'and draw nothing', (WidgetTester tester) async {
      final TH2FileEditController controller = await open(
        tester,
        style: style,
        size: const Size(390, 844),
        isTouch: true,
      );
      final int before = lineCount(controller);

      MPSymbolCatalog.use(controller, MPSymbolCatalog.fromID('line/wall')!);
      await tester.pump();

      final Rect page = pageRect(tester, controller);
      final Offset middle = page.center;
      final Offset middleOnCanvas = controller.offsetScreenToCanvas(
        middle - page.topLeft,
      );
      final double scale = controller.canvasScale;
      final TestGesture first = await tester.startGesture(
        middle - const Offset(40, 0),
        pointer: 11,
      );
      final TestGesture second = await tester.startGesture(
        middle + const Offset(40, 0),
        pointer: 12,
      );

      for (int i = 0; i < 8; i++) {
        await first.moveBy(const Offset(-5, 0));
        await second.moveBy(const Offset(5, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await first.up();
      await second.moveBy(const Offset(30, 30));
      await second.up();
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.canvasScale, closeTo(scale * 2, scale * 0.02));
      expect(
        (controller.offsetScreenToCanvas(middle - page.topLeft) -
                middleOnCanvas)
            .distance,
        lessThan(1),
      );
      expect(lineCount(controller), before);
      expect(controller.hasUndo, isFalse);
    });

    testWidgets('${style.name}: a line drawn point by point ends with a '
        'button', (WidgetTester tester) async {
      final TH2FileEditController controller = await open(
        tester,
        style: style,
        isTouch: true,
      );
      final int before = lineCount(controller);

      MPStyleCommands(controller).line.onTap!();
      await tester.pump();

      final Offset start = pageRect(tester, controller).center;

      await tester.tapAt(start - const Offset(100, 100));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tapAt(start - const Offset(20, 120));
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.areaLineCreationController.newLine, isNotNull);
      await tester.tap(
        find.byKey(const ValueKey<String>('MPFinishLineButton')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.areaLineCreationController.newLine, isNull);
      expect(lineCount(controller), before + 1);
    });
  }

  testWidgets('after a pen, a finger moves the page', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.sketchbook,
      size: const Size(1180, 820),
      isTouch: true,
    );

    MPSymbolCatalog.use(controller, MPSymbolCatalog.fromID('line/wall')!);
    await tester.pump();

    final int before = lineCount(controller);
    final Offset start = pageRect(tester, controller).center;

    Future<void> stroke(PointerDeviceKind kind, int pointer) async {
      final TestGesture gesture = await tester.startGesture(
        start,
        kind: kind,
        pointer: pointer,
      );

      for (int i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 200));
    }

    await stroke(PointerDeviceKind.stylus, 21);
    expect(lineCount(controller), before + 1);

    final Offset corner = controller.offsetScreenToCanvas(Offset.zero);
    final double scale = controller.canvasScale;

    await stroke(PointerDeviceKind.touch, 22);
    expect(lineCount(controller), before + 1);
    expect(
      (controller.offsetScreenToCanvas(Offset.zero) - corner).dx * scale,
      closeTo(-100, 1),
    );
  });

  testWidgets('radial: a quick mark takes the tool in its direction', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.radial,
    );
    final Offset start = pageRect(tester, controller).center;

    Future<void> mark(Offset direction) async {
      final TestGesture gesture = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );

      await gesture.moveBy(direction);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await mark(const Offset(60, 0));
    expect(MPStyleCommands(controller).point.isOn, isTrue);
    await mark(const Offset(60, 60));
    expect(MPStyleCommands(controller).area.isOn, isTrue);
    await mark(const Offset(0, -300));
    expect(MPStyleCommands(controller).draw.isOn, isTrue);
    await mark(const Offset(-60, 0));
    expect(controller.isSelectMode, isTrue);
    expect(find.byKey(const ValueKey<String>('MPRadialRing')), findsNothing);
  });

  testWidgets('radial: a tap on the round button opens the ring, a second '
      'tap picks a favorite', (WidgetTester tester) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.radial,
      size: const Size(390, 844),
      isTouch: true,
    );

    await tester.tap(find.byKey(const ValueKey<String>('MPRadialPuck')));
    await tester.pump(const Duration(milliseconds: 300));

    final Finder ring = find.byKey(const ValueKey<String>('MPRadialRing'));

    expect(ring, findsOneWidget);

    final Offset center = tester.getCenter(ring);
    final MPRadialGeometry geometry = MPRadialGeometry.of(
      MPStyleMetrics.forSize(const Size(390, 844)),
      tester.getSize(ring),
    );

    await tester.tapAt(center + geometry.outerCenter(3, 12));
    await tester.pump(const Duration(milliseconds: 300));
    expect(ring, findsNothing);
    expect(MPSymbolCatalog.inUse(controller), MPSymbolCatalog.favorites[3]);
  });

  testWidgets('the search finds a symbol by its name and Enter takes it', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.radial,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'gypsum fl');
    await tester.pump();
    expect(find.byType(MPSymbolTile), findsWidgets);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(MPSymbolCatalog.inUse(controller)?.type, 'gypsumFlower');
  });

  testWidgets('a style can be chosen from the classic one and back', (
    WidgetTester tester,
  ) async {
    await open(tester, style: MPInterfaceStyle.classic);
    await tester.tap(
      find.byKey(const ValueKey<String>('TH2FileTabsPageInterfaceStyleButton')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('MPInterfaceStyle|sketchbook')),
    );
    await tester.pumpAndSettle();
    expect(MPInterfaceStyles.current, MPInterfaceStyle.sketchbook);
    expect(buttonOf('draw'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('MPInterfaceStyle|classic')),
    );
    await tester.pumpAndSettle();
    expect(buttonOf('draw'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final MPInterfaceStyle style in <MPInterfaceStyle>[
    MPInterfaceStyle.workbench,
    MPInterfaceStyle.sketchbook,
  ]) {
    testWidgets('${style.name}: the drawing is clipped without a keyboard', (
      WidgetTester tester,
    ) async {
      bool isClipping() => locator.mpSettingsController.getBoolWithDefault(
        MPSettingID.TH2Edit_ClipAtScrapBorder,
      );

      addTearDown(
        () => locator.mpSettingsController.setBool(
          MPSettingID.TH2Edit_ClipAtScrapBorder,
          false,
        ),
      );

      final TH2FileEditController controller = await open(
        tester,
        style: style,
        size: const Size(390, 844),
        isTouch: true,
      );
      final Finder clip = find.text(
        locator.appLocalizations.mpSettingsSettingTH2EditClipAtScrapBorder,
      );

      expect(isClipping(), isFalse);
      await tester.tap(
        find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(clip);
      await tester.pumpAndSettle();
      await tester.tap(clip);
      await tester.pumpAndSettle();
      expect(isClipping(), isTrue);
      expect(MPStyleCommands(controller).clip.isOn, isTrue);

      // The search has it too, by name.
      MPStyleCommands(controller).all
          .singleWhere((MPStyleCommand command) => command.id == 'clip')
          .onTap!();
      await tester.pumpAndSettle();
      expect(isClipping(), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  for (final MPInterfaceStyle style in _newStyles) {
    for (final MapEntry<String, (Size, double)> screen in _screens.entries) {
      testWidgets('${style.name}: wall warnings, one by one: ${screen.key}', (
        WidgetTester tester,
      ) async {
        project.write(
          'a.th2',
          'encoding utf-8\n'
              'scrap first -scale [1 0.01 m]\n'
              'line wall\n  0 0\n  200 200\nendline\n'
              'line wall\n  0 200\n  200 0\nendline\n'
              'endscrap\n',
        );
        locator.mpSettingsController.resetBool(
          MPSettingID.TH2Edit_ShowWallWarnings,
        );
        addTearDown(
          () => locator.mpSettingsController.resetBool(
            MPSettingID.TH2Edit_ShowWallWarnings,
          ),
        );

        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: screen.value.$1,
          pixelRatio: screen.value.$2,
          isTouch: true,
        );
        final Finder warnings = find.byKey(
          const ValueKey<String>('MPStyleWallWarnings'),
        );
        final int count =
            controller.wallCheckController.wallCheck.problems.length;

        expect(count, greaterThan(0));
        expect(
          find.descendant(of: warnings, matching: find.text('$count')),
          findsOneWidget,
        );
        expect(tester.getSize(warnings).height, greaterThanOrEqualTo(48));

        // It takes the press itself: nothing lies over it.
        await tester.tap(warnings, warnIfMissed: true);
        await tester.pumpAndSettle();
        expect(controller.statusBarMessage, contains('1 of $count'));
        expect(
          find.descendant(
            of: warnings,
            matching: find.text(controller.statusBarMessage),
          ),
          findsOneWidget,
        );

        MPStyleCommands(controller).wallWarnings.onTap!();
        await tester.pumpAndSettle();
        expect(warnings, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Not the ring: its floating bar can cover the banner.
  for (final MPInterfaceStyle style in _newStyles.where(
    (MPInterfaceStyle style) => style.isOffered,
  )) {
    for (final MapEntry<String, (Size, double)> screen in _screens.entries) {
      testWidgets('${style.name}: repeated IDs are fixed: ${screen.key}', (
        WidgetTester tester,
      ) async {
        project.write(
          'a.th2',
          'encoding utf-8\n'
              'scrap first -scale [1 0.01 m]\n'
              'point 0 0 station -id twice\n'
              'point 100 100 station -id twice\n'
              'endscrap\n',
        );

        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: screen.value.$1,
          pixelRatio: screen.value.$2,
          isTouch: true,
        );

        expect(controller.th2File.repeatedTHIDs, hasLength(1));
        await tester.tap(
          find.byKey(const ValueKey<String>('MPRepeatedTHIDsBannerFix')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('MPRepeatedTHIDsDialogFix')),
        );
        await tester.pumpAndSettle();
        expect(controller.th2File.repeatedTHIDs, isEmpty);
        expect(
          find.byKey(const ValueKey<String>('MPRepeatedTHIDsBanner')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final MPInterfaceStyle style in <MPInterfaceStyle>[
    MPInterfaceStyle.sketchbook,
    MPInterfaceStyle.workbench,
  ]) {
    for (final Size size in const <Size>[
      Size(320, 568),
      Size(390, 844),
      Size(844, 390),
      Size(768, 1024),
      Size(1366, 768),
    ]) {
      testWidgets('${style.name}: the totals leave the choices of the tools '
          'free at $size', (WidgetTester tester) async {
        locator.mpSettingsController.setBool(
          MPSettingID.TH2Edit_ShowScrapTotals,
          true,
        );
        addTearDown(
          () => locator.mpSettingsController.resetBool(
            MPSettingID.TH2Edit_ShowScrapTotals,
          ),
        );

        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: size,
          isTouch: true,
        );
        final Finder card = find.byKey(
          const ValueKey<String>('MPScrapTotalsCard'),
        );

        /// The scale bar of the drawing shows under the card.
        expect(
          tester.getRect(find.byType(TH2FileWidget)).bottom -
              tester.getRect(card).bottom,
          greaterThanOrEqualTo(mpLoupeBottomMargin),
        );

        void expectFree(String prefix, int count) {
          final Finder choices = find.byWidgetPredicate((Widget widget) {
            final Key? key = widget.key;

            return (key is ValueKey<String>) && key.value.startsWith(prefix);
          });

          expect(choices, findsNWidgets(count));
          expect(choices.hitTestable(), findsNWidgets(count));
          for (int i = 0; i < count; i++) {
            expect(
              tester.getRect(choices.at(i)).overlaps(tester.getRect(card)),
              isFalse,
            );
          }
        }

        controller.stateController.onButtonPressed(
          MPButtonType.addFreehandLine,
        );
        await tester.pumpAndSettle();
        expectFree('MPLineFinish|', 3);
        controller.stateController.onButtonPressed(MPButtonType.addPoint);
        await tester.pumpAndSettle();
        expectFree('MPScatterBrush|', 1);
        await tester.tap(
          find.byKey(const ValueKey<String>('MPScatterBrush|on')),
        );
        await tester.pumpAndSettle();
        expectFree('MPScatterBrush|', 8);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('walls are suggested from the view panel', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.sketchbook,
      size: const Size(390, 844),
      isTouch: true,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suggest walls'));
    await tester.pumpAndSettle();
    expect(controller.suggestedWallsController.isShowing, isTrue);

    /// This drawing is in no project: the card says so.
    expect(
      find.text(AppLocalizationsEn().mpSuggestedWallsNoProject),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('MPSuggestedWallsCancel')),
    );
    await tester.pumpAndSettle();
    expect(controller.suggestedWallsController.isShowing, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final MPInterfaceStyle style in <MPInterfaceStyle>[
    MPInterfaceStyle.sketchbook,
    MPInterfaceStyle.workbench,
  ]) {
    testWidgets('${style.name}: a finger measures on a phone', (
      WidgetTester tester,
    ) async {
      final TH2FileEditController controller = await open(
        tester,
        style: style,
        size: const Size(390, 844),
        isTouch: true,
      );
      final Finder button = find.text('Measure');

      /// On the screen without scrolling the tools.
      expect(tester.getRect(button).right, lessThan(390));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(controller.isMeasuring, isTrue);

      final TestGesture finger = await tester.startGesture(
        const Offset(120, 380),
      );

      await finger.moveTo(const Offset(180, 380));
      await finger.moveTo(const Offset(260, 380));
      await finger.up();
      await tester.pumpAndSettle();
      expect(controller.measureController.measurements, hasLength(1));
      expect(
        find.byKey(const ValueKey<String>('MPMeasureClear')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      expect(controller.isMeasuring, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (MPSettingID setting, String id) in <(MPSettingID, String)>[
    (MPSettingID.TH2Edit_ShowWallWarnings, 'wallWarnings'),
    (MPSettingID.TH2Edit_ShowNeighboringScraps, 'neighboringScraps'),
    (MPSettingID.TH2Edit_ShowScrapTotals, 'scrapTotals'),
  ]) {
    testWidgets('$id has a switch in the options', (WidgetTester tester) async {
      bool isOn() => locator.mpSettingsController.getBoolWithDefault(setting);

      addTearDown(() => locator.mpSettingsController.resetBool(setting));

      final TH2FileEditController controller = await open(
        tester,
        style: MPInterfaceStyle.sketchbook,
        size: const Size(390, 844),
        isTouch: true,
      );
      final bool wasOn = isOn();
      final MPStyleCommand command = MPStyleCommands(controller).all
          .singleWhere((MPStyleCommand command) => command.id == id);

      expect(command.isOn, wasOn);
      await tester.tap(
        find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(command.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(command.label));
      await tester.pumpAndSettle();
      expect(isOn(), !wasOn);
      command.onTap!();
      await tester.pumpAndSettle();
      expect(isOn(), wasOn);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the ring is set aside: it is not among the styles to choose', (
    WidgetTester tester,
  ) async {
    await open(tester, style: MPInterfaceStyle.sketchbook);
    await tester.tap(
      find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
    );
    await tester.pumpAndSettle();
    for (final MPInterfaceStyle style in MPInterfaceStyle.values) {
      expect(
        find.byKey(ValueKey<String>('MPInterfaceStyle|${style.name}')),
        (style == MPInterfaceStyle.radial) ? findsNothing : findsOneWidget,
      );
    }
  });

  for (final (AppLocalizations texts, String select)
      in <(AppLocalizations, String)>[
        (AppLocalizationsFr(), 'Choisir'),
        (AppLocalizationsPt(), 'Seleção'),
      ]) {
    testWidgets('the styles speak ${texts.localeName}', (
      WidgetTester tester,
    ) async {
      for (final MPInterfaceStyle style in <MPInterfaceStyle>[
        MPInterfaceStyle.workbench,
        MPInterfaceStyle.sketchbook,
      ]) {
        await open(
          tester,
          style: style,
          size: const Size(390, 844),
          isTouch: true,
          locale: Locale(texts.localeName),
        );
        expect(find.text(select), findsOneWidget, reason: style.name);
        await tester.tap(
          find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: style.name);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });
  }
}
