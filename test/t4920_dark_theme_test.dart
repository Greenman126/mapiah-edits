// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_options_panel.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_theme.dart';
import 'package:mapiah/src/widgets/mp_material_app_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

double _contrast(Color a, Color b) {
  final double first = a.computeLuminance() + 0.05;
  final double second = b.computeLuminance() + 0.05;

  return (first > second) ? (first / second) : (second / first);
}

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator locator = MPLocator();

  setUp(() async {
    locator.appLocalizations = AppLocalizationsEn();
    await locator.mpSettingsController.initialized;
  });

  tearDown(() {
    locator.mpSettingsController.resetEnum(MPSettingID.Main_Theme);
    locator.mpSettingsController.setBool(MPSettingID.TH2Edit_DarkDrawing, true);
    MPInterfaceStyles.current = MPInterfaceStyle.classic;
  });

  test('the drawing swaps paper and ink, and keeps the hues', () {
    expect(
      MPDarkTheme.filtered(Colors.white).toARGB32(),
      MPDarkTheme.paper.toARGB32(),
    );
    expect(
      MPDarkTheme.filtered(Colors.black).toARGB32(),
      MPDarkTheme.ink.toARGB32(),
    );

    for (final Color color in <Color>[
      const Color(0xFFE6194B),
      const Color(0xFF000075),
      const Color(0xFF2E7D32),
      const Color(0xFFF58231),
    ]) {
      final Color dark = MPDarkTheme.filtered(color);

      expect(
        HSLColor.fromColor(dark).hue,
        closeTo(HSLColor.fromColor(color).hue, 25),
        reason: '$color',
      );
      expect(_contrast(dark, MPDarkTheme.paper), greaterThan(3));
    }
  });

  test('the text of the dark styles is easy to read', () {
    for (final MPInterfaceStyle style in MPInterfaceStyle.values) {
      final MPStyleTheme theme = MPStyleTheme.of(style, isDark: true);

      for (final Color background in <Color>[theme.bar, theme.panel]) {
        expect(_contrast(theme.onBar, background), greaterThan(7));
        expect(_contrast(theme.onBarSoft, background), greaterThan(4.5));
      }
      expect(_contrast(theme.onAccent, theme.accent), greaterThan(4.5));
    }
  });

  test('the windows over the drawing are dark in the dark theme', () {
    for (final MPInterfaceStyle style in MPInterfaceStyle.values) {
      for (final Brightness brightness in Brightness.values) {
        final ColorScheme colors = MPStyleTheme.appTheme(
          ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFFE25B30),
              brightness: brightness,
            ),
          ),
          style,
        ).colorScheme;

        for (final (Color back, Color text) in <(Color, Color)>[
          (colors.primaryFixed, colors.onPrimaryFixed),
          (colors.secondaryFixed, colors.onSecondaryFixedVariant),
          (colors.secondaryFixedDim, colors.onSecondaryFixed),
          (colors.tertiaryFixed, colors.onTertiaryFixed),
        ]) {
          final double a = back.computeLuminance();
          final double b = text.computeLuminance();

          expect(a < b, brightness == Brightness.dark, reason: style.name);
          expect(
            (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05),
            greaterThan(4.5),
            reason: '${style.name} ${brightness.name}',
          );
        }
      }
    }
  });

  testWidgets('the switch changes the windows and the drawing', (
    WidgetTester tester,
  ) async {
    late BuildContext inside;

    MPInterfaceStyles.current = MPInterfaceStyle.sketchbook;
    await tester.pumpWidget(
      MPMaterialAppWidget(
        navigatorKey: GlobalKey<NavigatorState>(),
        home: Scaffold(
          body: Column(
            children: <Widget>[
              MPDarkTheme.drawing(
                child: Builder(
                  builder: (BuildContext context) {
                    inside = context;

                    return const SizedBox.square(dimension: 10);
                  },
                ),
              ),
              Expanded(child: MPStyleScope.around(const MPStyleOptionsPanel())),
            ],
          ),
        ),
      ),
    );

    BuildContext panel() => tester.element(find.byType(MPStyleOptionsPanel));
    ColorFilter filter() => tester
        .widget<ColorFiltered>(find.byType(ColorFiltered).first)
        .colorFilter;

    expect(MPDarkTheme.isOn(panel()), isFalse);
    expect(filter(), isNot(MPDarkTheme.drawingFilter));
    expect(find.text('Dark drawing in the dark theme'), findsNothing);

    await tester.tap(find.text('Dark theme'));
    await tester.pumpAndSettle();

    expect(MPDarkTheme.isOn(panel()), isTrue);
    expect(MPStyleScope.of(panel()).theme, MPStyleTheme.sketchbookDark);
    expect(filter(), MPDarkTheme.drawingFilter);

    /// What is under the filter is still drawn as on paper.
    expect(Theme.of(inside).colorScheme.brightness, Brightness.light);

    await tester.tap(find.text('Dark drawing in the dark theme'));
    await tester.pumpAndSettle();

    expect(MPDarkTheme.isOn(panel()), isTrue);
    expect(filter(), isNot(MPDarkTheme.drawingFilter));
  });
}
