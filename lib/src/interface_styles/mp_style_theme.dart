// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:material_ui/material_ui.dart';

/// The colors of each style's bars and panels. The drawing area stays white,
/// as the printed map.
class MPStyleTheme {
  final Color bar;
  final Color onBar;

  /// Labels that matter less; still at least 4.5:1 on [bar].
  final Color onBarSoft;
  final Color panel;
  final Color line;
  final Color accent;
  final Color onAccent;

  const MPStyleTheme({
    required this.bar,
    required this.onBar,
    required this.onBarSoft,
    required this.panel,
    required this.line,
    required this.accent,
    required this.onAccent,
  });

  /// Drafting table: cool neutral, one blue.
  static const MPStyleTheme workbench = MPStyleTheme(
    bar: Color(0xFFE9ECEF),
    onBar: Color(0xFF1B2127),
    onBarSoft: Color(0xFF4A545E),
    panel: Color(0xFFF7F8FA),
    line: Color(0xFFC4CBD2),
    accent: Color(0xFF1559B7),
    onAccent: Color(0xFFFFFFFF),
  );

  /// The yellow cover of a surveyor's field book.
  static const MPStyleTheme sketchbook = MPStyleTheme(
    bar: Color(0xFFF7C52B),
    onBar: Color(0xFF1C1600),
    onBarSoft: Color(0xFF4D3F00),
    panel: Color(0xFFFFF3CC),
    line: Color(0xFFD29F00),
    accent: Color(0xFF1C1600),
    onAccent: Color(0xFFFFD84D),
  );

  /// [workbench] at night.
  static const MPStyleTheme workbenchDark = MPStyleTheme(
    bar: Color(0xFF20262B),
    onBar: Color(0xFFE6EAED),
    onBarSoft: Color(0xFFABB5BD),
    panel: Color(0xFF293036),
    line: Color(0xFF47525B),
    accent: Color(0xFF8DBBFF),
    onAccent: Color(0xFF06244C),
  );

  /// [sketchbook] at night: the yellow is left for what is in use.
  static const MPStyleTheme sketchbookDark = MPStyleTheme(
    bar: Color(0xFF2A2510),
    onBar: Color(0xFFF6EBC4),
    onBarSoft: Color(0xFFC4B67F),
    panel: Color(0xFF332D16),
    line: Color(0xFF655823),
    accent: Color(0xFFF7C52B),
    onAccent: Color(0xFF1C1600),
  );

  /// Dark tools around a white page.
  static const MPStyleTheme radial = MPStyleTheme(
    bar: Color(0xFF20262B),
    onBar: Color(0xFFF2F5F6),
    onBarSoft: Color(0xFFB4BFC5),
    panel: Color(0xFF2B3338),
    line: Color(0xFF4A555C),
    accent: Color(0xFF53D8C9),
    onAccent: Color(0xFF05211E),
  );

  static MPStyleTheme of(MPInterfaceStyle style, {required bool isDark}) =>
      switch (style) {
        MPInterfaceStyle.sketchbook => isDark ? sketchbookDark : sketchbook,
        MPInterfaceStyle.radial => radial,
        _ => isDark ? workbenchDark : workbench,
      };

  /// The theme for the windows with options, dialogs and pages that the
  /// styles share, in the colors of [style], light or dark as [base].
  static ThemeData appTheme(ThemeData base, MPInterfaceStyle style) {
    if (style.isClassic) {
      return base.copyWith(
        colorScheme: MPDarkTheme.windowColors(base.colorScheme),
      );
    }

    return base.copyWith(
      colorScheme: MPDarkTheme.windowColors(
        ColorScheme.fromSeed(
          seedColor: switch (style) {
            MPInterfaceStyle.sketchbook => const Color(0xFF7A5C00),
            MPInterfaceStyle.radial => const Color(0xFF006A61),
            _ => workbench.accent,
          },
          brightness: base.brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.content,
        ),
      ),
    );
  }

  /// These colors for the widgets of the toolkit, such as text fields.
  ThemeData themeData(ThemeData base) {
    final Brightness brightness = ThemeData.estimateBrightnessForColor(panel);
    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: onAccent,
          surface: panel,
          onSurface: onBar,
          onSurfaceVariant: onBarSoft,
          outline: onBarSoft,
          outlineVariant: line,
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      splashFactory: base.splashFactory,
      fontFamily: base.textTheme.bodyMedium?.fontFamily,
    );
  }
}
