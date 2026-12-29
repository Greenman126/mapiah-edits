// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/pages/th2_file_tabs_page.dart';
import 'package:material_ui/material_ui.dart';

import 'th2_element_tree_test_aux.dart';
import 'th_test_aux.dart';

const String _drawing =
    'encoding utf-8\n'
    'scrap first -scale [0 0 400 0 0 0 10 0 m]\n'
    'line wall\n  0 0\n  400 0\n  400 300\nendline\n'
    'endscrap\n';

/// Logical sizes, and how many times as big as usual the text is.
const Map<String, (Size, double)> _screens = <String, (Size, double)>{
  'small phone': (Size(320, 568), 1),
  'phone': (Size(390, 844), 1),
  'phone, big text': (Size(390, 844), 1.6),
  'phone sideways': (Size(844, 390), 1),
  'small phone sideways, big text': (Size(568, 320), 1.6),
  'tablet': (Size(768, 1024), 1),
  'laptop': (Size(1366, 768), 1),
  '4K at 100%': (Size(3840, 2160), 1),
};

void main() {
  if (!THTestAux.ensureTestEnvironment()) {
    throw StateError('The test environment could not be initialized.');
  }

  final MPLocator locator = MPLocator();
  late TH2TreeTestProject project;

  void forget() {
    MPGuides.reset();
    MPInterfaceStyles.current = MPInterfaceStyle.classic;
    MPInterfaceStyles.isTouch = false;
    MPStyleCommands.isFreehand = true;
    locator.mpSettingsController.setBool(
      MPSettingID.Internal_TutorialSeen,
      false,
    );
  }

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
    forget();
    project = TH2TreeTestProject.create();
    project.write('a.th2', _drawing);
    addTearDown(project.delete);
    addTearDown(forget);
  });

  Future<TH2FileEditController> open(
    WidgetTester tester, {
    MPInterfaceStyle style = MPInterfaceStyle.sketchbook,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isTouch = true,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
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

  final Finder card = find.byKey(const ValueKey<String>('MPGuideCard'));
  final Finder next = find.byKey(const ValueKey<String>('MPGuideNextButton'));

  Finder buttonOf(String id) => find.byWidgetPredicate(
    (Widget widget) => (widget is MPStyleButton) && (widget.command.id == id),
  );

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  test('it starts by itself only once', () {
    MPGuides.startTutorialOnce();
    expect(MPGuides.current, isNotNull);
    MPGuides.close();
    expect(MPGuides.current, isNull);
    MPGuides.startTutorialOnce();
    expect(MPGuides.current, isNull);
  });

  test('a guide that is kept closes to a button and comes back after the '
      'tutorial', () {
    final MPGuide kept = MPGuide(
      title: 'Kept',
      isKept: true,
      steps: ({required bool isTouch}) => const <MPGuideStep>[
        MPGuideStep(title: 'a', text: 'a'),
        MPGuideStep(title: 'b', text: 'b'),
      ],
    );

    MPGuides.start(kept, index: 1);
    MPGuides.startTutorial();
    expect(MPGuides.current, isNot(kept));
    MPGuides.close();
    expect(MPGuides.current, kept);
    expect(MPGuides.index, 1);
    MPGuides.close();
    expect(MPGuides.current, kept);
    expect(MPGuides.isOpen, isFalse);
  });

  testWidgets('it scrolls where a warning leaves it no room', (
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
    await open(tester, size: const Size(568, 320));
    MPGuides.startTutorial();
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(card, findsOneWidget);
  });

  for (final MPInterfaceStyle style in <MPInterfaceStyle>[
    MPInterfaceStyle.workbench,
    MPInterfaceStyle.sketchbook,
  ]) {
    for (final Size size in const <Size>[Size(390, 844), Size(844, 390)]) {
      testWidgets('${style.name} shows it beside the cards of the tools at '
          '${size.width}', (WidgetTester tester) async {
        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: size,
        );

        MPGuides.startTutorial();
        await tester.pump();

        for (final (String key, VoidCallback toggle)
            in <(String, VoidCallback)>[
              ('MPMeasureCard', controller.toggleMeasuring),
              (
                'MPSuggestedWallsCard',
                controller.suggestedWallsController.toggle,
              ),
            ]) {
          toggle();
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(
            tester
                .getRect(find.byKey(ValueKey<String>(key)))
                .overlaps(tester.getRect(card)),
            isFalse,
            reason: key,
          );
        }
      });
    }
  }

  for (final MPInterfaceStyle style in <MPInterfaceStyle>[
    MPInterfaceStyle.workbench,
    MPInterfaceStyle.sketchbook,
  ]) {
    for (final MapEntry<String, (Size, double)> screen in _screens.entries) {
      for (final Locale locale in AppLocalizations.supportedLocales) {
        testWidgets('${style.name} has room for it: ${screen.key}, $locale', (
          WidgetTester tester,
        ) async {
          final Size size = screen.value.$1;

          await open(
            tester,
            style: style,
            size: size,
            textScale: screen.value.$2,
            locale: locale,
          );
          MPGuides.startTutorial();
          await tester.pump();
          await tester.pump();

          final int steps = MPGuides.current!.steps(isTouch: true).length;

          for (int i = 0; i < steps; i++) {
            final Rect rect = tester.getRect(card);

            expect(tester.takeException(), isNull, reason: 'step $i');
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(size.width));
            expect(rect.bottom, lessThanOrEqualTo(size.height));

            /// There is still a page to draw on.
            if (size.height > 600) {
              expect(rect.height, lessThan(size.height * 0.451));
            }
            await press(tester, next);
          }
          expect(card, findsNothing);
          expect(MPGuides.highlighted, isNull);
        });
      }
    }

    testWidgets('${style.name}: each step ends by doing it', (
      WidgetTester tester,
    ) async {
      final TH2FileEditController controller = await open(tester, style: style);

      MPGuides.startTutorial();
      await tester.pump();
      await tester.pump();
      expect(MPGuides.index, 0);

      Future<void> waitForNext(int index) async {
        await tester.pump(const Duration(milliseconds: 100));
        expect(MPGuides.index, index - 1, reason: 'not yet $index');
        await tester.pump(const Duration(milliseconds: 1300));
        await tester.pump();
        expect(MPGuides.index, index);
      }

      const Offset middle = Offset(195, 480);

      /// The view that moves by itself is not the user's.
      controller.zoomIn();
      await tester.pump(const Duration(seconds: 2));
      expect(MPGuides.index, 0);

      final TestGesture one = await tester.startGesture(
        middle - const Offset(30, 0),
        kind: PointerDeviceKind.touch,
      );
      final TestGesture two = await tester.startGesture(
        middle + const Offset(30, 0),
        pointer: 7,
        kind: PointerDeviceKind.touch,
      );

      for (int i = 0; i < 5; i++) {
        await one.moveBy(const Offset(-5, 0));
        await two.moveBy(const Offset(5, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await waitForNext(1);

      expect(MPGuides.highlighted, 'draw');
      await press(tester, buttonOf('draw'));
      expect(MPGuides.highlighted, isNull);

      final TestGesture finger = await tester.startGesture(
        const Offset(100, 450),
        kind: PointerDeviceKind.touch,
      );

      await tester.pump(const Duration(milliseconds: 120));
      for (int i = 0; i < 12; i++) {
        await finger.moveBy(Offset(12, i.isEven ? 6 : -4));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await waitForNext(2);

      expect(MPGuides.highlighted, 'point');
      await press(tester, buttonOf('point'));
      await tester.tapAt(const Offset(280, 560));
      await tester.pump(const Duration(milliseconds: 400));
      await waitForNext(3);

      expect(MPGuides.highlighted, 'select');
      await press(tester, buttonOf('select'));
      await tester.tapAt(const Offset(280, 560));
      await tester.pump(const Duration(milliseconds: 400));
      await waitForNext(4);

      expect(MPGuides.highlighted, 'undo');
      await press(tester, buttonOf('undo'));
      await waitForNext(5);

      expect(MPGuides.highlighted, 'view');
      await tester.pump(const Duration(seconds: 3));
      expect(MPGuides.index, 5);
      await press(tester, next);
      expect(card, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${style.name}: the View panel has it', (
      WidgetTester tester,
    ) async {
      await open(tester, style: style);
      expect(card, findsNothing);
      await tester.tap(
        find.byKey(const ValueKey<String>('MPStyleOptionsButton')),
      );
      await tester.pumpAndSettle();

      final Finder tutorial = find.byKey(
        const ValueKey<String>('MPTutorialButton'),
      );

      await tester.ensureVisible(tutorial);
      await tester.pumpAndSettle();
      await tester.tap(tutorial);
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      await press(
        tester,
        find.byKey(const ValueKey<String>('MPGuideCloseButton')),
      );
      expect(card, findsNothing);
    });
  }
}
