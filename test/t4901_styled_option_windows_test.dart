// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_option_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_overlay_window_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/controllers/types/mp_window_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_styled_option_window.dart';
import 'package:mapiah/src/pages/th2_file_tabs_page.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:mapiah/src/widgets/mp_option_widget.dart';
import 'package:mapiah/src/widgets/mp_snap_targets_widget.dart';
import 'package:mapiah/src/widgets/mp_tile_widget.dart';
import 'package:mapiah/src/widgets/types/mp_option_state_type.dart';
import 'package:mapiah/src/widgets/types/mp_widget_position_type.dart';
import 'package:material_ui/material_ui.dart';

import 'th2_element_tree_test_aux.dart';
import 'th_test_aux.dart';

const String _drawing =
    'encoding utf-8\n'
    'scrap first -scale [0 0 400 0 0 0 10 0 m]\n'
    'line wall\n  0 0\n  400 0\n  400 300\nendline\n'
    'point 100 100 stalactite\n'
    'endscrap\n';

/// Logical sizes, and how many times as big as usual the text is.
const Map<String, (Size, double)> _screens = <String, (Size, double)>{
  'small phone': (Size(320, 568), 1),
  'phone': (Size(390, 844), 1),
  'phone, big text': (Size(390, 844), 1.6),
  'phone sideways': (Size(844, 390), 1),
  'small phone sideways': (Size(568, 320), 1),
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
      MPInterfaceStyles.current = MPInterfaceStyle.classic;
      MPInterfaceStyles.isTouch = false;
    });
  });

  Future<TH2FileEditController> open(
    WidgetTester tester, {
    MPInterfaceStyle style = MPInterfaceStyle.sketchbook,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isTouch = true,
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
        home: TH2FileTabsPage(th2FilePaths: <String>[path]),
      ),
    );
    await tester.pump();
    await settleTH2Load(tester, path);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    return locator.mpGeneralController.getTH2FileEditControllerIfExists(path)!;
  }

  Finder window() => find.byType(MPStyledOptionWindow);

  Rect frame(WidgetTester tester) => tester.getRect(
    find.byKey(
      tester.widgetList<MPStyledOptionWindow>(window()).last.windowKey,
    ),
  );

  /// What is pressed in the last window and is too small for a finger.
  List<String> smallTargets(WidgetTester tester) {
    final List<String> small = <String>[];
    final Finder pressed = find.descendant(
      of: window().last,
      matching: find.byWidgetPredicate(
        (Widget widget) =>
            (widget is ListTile) ||
            (widget is MPTileWidget) ||
            (widget is ButtonStyleButton) ||
            (widget is TextField) ||
            (widget is Checkbox) ||
            (widget is Radio) ||
            (widget is Switch),
      ),
    );

    for (final Element element in pressed.evaluate()) {
      if ((element.widget is! ListTile) &&
          (element.findAncestorWidgetOfExactType<ListTile>() != null)) {
        continue;
      }

      final RenderBox box = element.renderObject! as RenderBox;
      final Rect rect = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );

      if (rect.height < 47.9) {
        small.add('${element.widget.runtimeType} ${rect.size}');
      }
    }

    return small;
  }

  /// What is wrong with the last window that was opened.
  List<String> look(
    WidgetTester tester,
    String step,
    Size size, {
    bool isTouch = true,
  }) {
    final List<String> problems = <String>[];
    Object? error;

    while ((error = tester.takeException()) != null) {
      problems.add('$step: ${'$error'.split('\n').first}');
    }
    if (window().evaluate().isEmpty) {
      return problems..add('$step: no window');
    }

    final Rect rect = frame(tester);

    if ((rect.left < 0) ||
        (rect.top < 0) ||
        (rect.right > size.width) ||
        (rect.bottom > size.height)) {
      problems.add('$step: outside of the screen: $rect');
    }
    if (isTouch) {
      problems.addAll(
        smallTargets(tester).map((String small) => '$step: $small'),
      );
    }

    return problems;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final MapEntry<String, (Size, double)> screen in _screens.entries) {
    testWidgets('every option fits a finger: ${screen.key}', (
      WidgetTester tester,
    ) async {
      final Size size = screen.value.$1;
      final TH2FileEditController controller = await open(
        tester,
        size: size,
        textScale: screen.value.$2,
      );
      final List<String> problems = <String>[];

      controller.stateController.onButtonPressed(
        MPButtonType.selectAllElements,
      );
      await tester.pump();
      for (final THCommandOptionType type in THCommandOptionType.values) {
        controller.overlayWindowController.showOptionChoicesOverlayWindow(
          outerAnchorPosition: Offset(size.width * 0.8, size.height * 0.8),
          optionInfo: MPOptionInfo(type: type, state: MPOptionStateType.unset),
        );
        await tester.pump();
        await tester.pump();

        void check(String step) =>
            problems.addAll(look(tester, '${type.name} $step', size));

        check('as it opens');

        final Finder choices = find.descendant(
          of: window(),
          matching: find.byWidgetPredicate(
            (Widget widget) => widget is RadioListTile,
          ),
        );
        final int count = choices.evaluate().length;

        for (int i = 1; (i < count) && (i < 5); i++) {
          if (THCommandOption.isMultipleChoiceOptions(type)) {
            break;
          }
          await tester.ensureVisible(choices.at(i));
          await tester.pump();
          await tester.tap(choices.at(i));
          await tester.pump();
          await tester.pump();
          if (window().evaluate().isEmpty) {
            break;
          }
          check('choice $i');
        }
        controller.overlayWindowController.setShowOverlayWindow(
          MPWindowType.optionChoices,
          false,
        );
        await tester.pump();
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }

  for (final MPInterfaceStyle style in <MPInterfaceStyle>[
    MPInterfaceStyle.sketchbook,
    MPInterfaceStyle.workbench,
  ]) {
    for (final MapEntry<String, (Size, double)> screen in _screens.entries) {
      for (final bool isTouch in <bool>[true, false]) {
        testWidgets('the other windows fit: ${style.name}, ${screen.key}, '
            '${isTouch ? 'finger' : 'mouse'}', (WidgetTester tester) async {
          final Size size = screen.value.$1;
          final TH2FileEditController controller = await open(
            tester,
            style: style,
            size: size,
            textScale: screen.value.$2,
            isTouch: isTouch,
          );
          final TH2FileEditOverlayWindowController windows =
              controller.overlayWindowController;
          final Offset middle = size.center(Offset.zero);
          final List<String> problems = <String>[];

          Future<void> check(String name, MPWindowType type) async {
            await settle(tester);
            if (windows.opensInPanel(type)) {
              /// Of a panel, only errors count here.
              while (tester.takeException() != null) {
                problems.add('$name: error in the panel');
              }
            } else {
              problems.addAll(look(tester, name, size, isTouch: isTouch));
            }
            windows.setShowOverlayWindow(type, false);
            await settle(tester);
            if (window().evaluate().isNotEmpty) {
              problems.add('$name: does not close');
            }
          }

          for (final MPWindowType type in <MPWindowType>[
            MPWindowType.snapTargets,
            MPWindowType.changeImage,
            MPWindowType.defaultOptions,
          ]) {
            windows.setShowOverlayWindow(type, true);
            await check(type.name, type);
          }

          windows.performShowScrapOptionsOverlayWindow(
            innerAnchorType: MPWidgetPositionType.centerRight,
            outerAnchorPosition: middle,
            scrapMPID: controller.activeScrapID,
          );
          await check('scrap', MPWindowType.scrapOptions);

          for (final THElementType elementType in <THElementType>[
            THElementType.point,
            THElementType.line,
            THElementType.area,
          ]) {
            windows.showPLATypeOverlayWindow(
              outerAnchorPosition: middle,
              elementType: elementType,
              selectedPLAType: null,
            );
            await check('types of ${elementType.name}', MPWindowType.plaTypes);
          }

          controller.stateController.onButtonPressed(
            MPButtonType.selectAllElements,
          );
          await settle(tester);
          controller.optionEditController.updateOptionStateMap();
          windows.setShowOverlayWindow(
            MPWindowType.commandOptions,
            true,
            outerAnchorPosition: middle,
          );
          await check('options', MPWindowType.commandOptions);

          windows.perfomToggleLineSegmentTypeOptionsOverlayWindow(
            outerAnchorPosition: middle,
          );
          await check('segments', MPWindowType.lineSegmentTypes);

          expect(problems, isEmpty, reason: problems.join('\n'));
        });
      }
    }
  }

  testWidgets('the button in the title closes a window', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(tester);

    controller.overlayWindowController.setShowOverlayWindow(
      MPWindowType.snapTargets,
      true,
    );
    await settle(tester);
    await tester.tap(
      find.byKey(const ValueKey<String>('MPOverlayWindowCloseButton')),
    );
    await settle(tester);
    expect(window(), findsNothing);
    expect(
      controller.overlayWindowController.getIsOverlayWindowShown(
        MPWindowType.snapTargets,
      ),
      isFalse,
    );
  });

  testWidgets('one option opens over the list and goes back to it', (
    WidgetTester tester,
  ) async {
    const Size size = Size(390, 844);
    final TH2FileEditController controller = await open(tester);
    final TH2FileEditOverlayWindowController windows =
        controller.overlayWindowController;

    controller.stateController.onButtonPressed(MPButtonType.selectAllElements);
    await settle(tester);
    controller.optionEditController.updateOptionStateMap();
    windows.setShowOverlayWindow(
      MPWindowType.commandOptions,
      true,
      outerAnchorPosition: const Offset(200, 400),
    );
    await settle(tester);
    expect(window(), findsOneWidget);

    final Finder option = find
        .descendant(of: window(), matching: find.byType(MPOptionWidget))
        .first;

    await tester.ensureVisible(option);
    await tester.pump();
    await tester.tap(option);
    await settle(tester);
    expect(window(), findsNWidgets(2));
    expect(look(tester, 'option', size), isEmpty);
    await tester.tap(
      find.byKey(const ValueKey<String>('MPOverlayWindowCloseButton')).last,
    );
    await settle(tester);
    expect(window(), findsOneWidget);
    expect(windows.getIsOverlayWindowShown(MPWindowType.commandOptions), true);
  });

  for (final Size size in const <Size>[Size(390, 844), Size(844, 390)]) {
    testWidgets('a window stays over the keyboard: $size', (
      WidgetTester tester,
    ) async {
      final TH2FileEditController controller = await open(tester, size: size);
      final double keyboard = size.height * 0.45;

      controller.stateController.onButtonPressed(
        MPButtonType.selectAllElements,
      );
      await settle(tester);
      controller.overlayWindowController.showOptionChoicesOverlayWindow(
        outerAnchorPosition: size.center(Offset.zero),
        optionInfo: MPOptionInfo(
          type: THCommandOptionType.id,
          state: MPOptionStateType.unset,
        ),
      );
      await settle(tester);
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await settle(tester);
      expect(look(tester, 'id', size), isEmpty);
      expect(frame(tester).bottom, lessThanOrEqualTo(size.height - keyboard));
    });
  }

  testWidgets('the classic windows are the original ones', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.classic,
      size: const Size(1366, 768),
      isTouch: false,
    );

    controller.overlayWindowController.setShowOverlayWindow(
      MPWindowType.snapTargets,
      true,
    );
    await settle(tester);
    expect(window(), findsNothing);
    expect(find.byType(MPSnapTargetsWidget), findsOneWidget);
  });
}
