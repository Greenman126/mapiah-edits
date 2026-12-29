// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/mp_settings_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:material_ui/material_ui.dart';

/// The colors of Mapiah's windows, as chosen in the settings.
enum MPAppTheme {
  light(ThemeMode.light),
  dark(ThemeMode.dark),

  /// As the device: many change by themselves in the evening.
  device(ThemeMode.system);

  final ThemeMode mode;

  const MPAppTheme(this.mode);
}

/// The dark theme. The windows get dark colors through their `ThemeData`. The
/// drawing gets them through one color filter over all its layers, so that
/// neither the symbols, whose colors are Therion's, nor the scanned sketches
/// need colors of their own for it.
abstract final class MPDarkTheme {
  /// What the white paper and the black ink become. Neither is pure, to be
  /// easier on the eyes in the dark.
  static const Color paper = Color(0xFF14181B);
  static const Color ink = Color(0xFFECEBE6);

  /// Swaps light and dark and keeps the hues: red walls stay red. Each color
  /// `c` with luma `Y` becomes `c + (1 - 2Y)`, then goes from [paper] to
  /// [ink] instead of from black to white.
  static final ColorFilter drawingFilter = ColorFilter.matrix(_filterMatrix());

  static MPSettingsController get _settings => MPLocator().mpSettingsController;

  /// Read inside an `Observer`, as the ones below, it rebuilds it when it
  /// changes.
  static MPAppTheme get choice {
    _settings.getTrigger(MPSettingID.Main_Theme);

    return _settings.getEnumWithDefault(MPSettingID.Main_Theme) as MPAppTheme;
  }

  static set choice(MPAppTheme value) =>
      _settings.setEnum(MPSettingID.Main_Theme, value);

  /// Whether the drawing is dark too, in the dark theme.
  static bool get isDrawingDark {
    _settings.getTrigger(MPSettingID.TH2Edit_DarkDrawing);

    return _settings.getBoolWithDefault(MPSettingID.TH2Edit_DarkDrawing);
  }

  static set isDrawingDark(bool value) =>
      _settings.setBool(MPSettingID.TH2Edit_DarkDrawing, value);

  /// As [isOn], outside of a `build` method.
  static bool get isChosen => switch (choice) {
    MPAppTheme.light => false,
    MPAppTheme.dark => true,
    MPAppTheme.device =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
  };

  static bool isOn(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// The windows over the drawing use the "fixed" colors, which are as light
  /// in a dark scheme as in a light one: in the dark they get the colors of
  /// its panels.
  static ColorScheme windowColors(ColorScheme colors) =>
      (colors.brightness == Brightness.light)
      ? colors
      : colors.copyWith(
          primaryFixed: colors.surfaceContainerHigh,
          onPrimaryFixed: colors.onSurface,
          secondaryFixed: colors.secondaryContainer,
          onSecondaryFixed: colors.onSurface,
          onSecondaryFixedVariant: colors.onSecondaryContainer,
          secondaryFixedDim: colors.surfaceContainerHighest,
          tertiaryFixed: colors.surfaceContainerHighest,
          onTertiaryFixed: colors.onSurface,
          tertiaryFixedDim: colors.tertiaryContainer,
        );

  /// [child], part of a drawing with its white background, in the colors of
  /// the theme.
  static Widget drawing({required Widget child, Key? key}) => Observer(
    key: key,
    builder: (BuildContext context) => ColorFiltered(
      /// Always there, so that a change of the theme keeps the state of
      /// [child].
      colorFilter: (isDrawingDark && isOn(context)) ? drawingFilter : _noFilter,

      /// What is drawn is on white until the filter changes it.
      child: Theme(
        data: isOn(context) ? _onPaper(Theme.of(context)) : Theme.of(context),
        child: child,
      ),
    ),
  );

  static ThemeData _onPaper(ThemeData theme) => theme.copyWith(
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(seedColor: theme.colorScheme.primary),
  );

  static const ColorFilter _noFilter = ColorFilter.mode(
    Color(0x00000000),
    BlendMode.dst,
  );

  static List<double> _filterMatrix() {
    const List<double> luma = <double>[0.2126, 0.7152, 0.0722];
    final List<double> paperChannels = <double>[paper.r, paper.g, paper.b];
    final List<double> inkChannels = <double>[ink.r, ink.g, ink.b];
    const double maxChannel = 255;

    return <double>[
      for (int row = 0; row < luma.length; row++) ...<double>[
        for (int column = 0; column < luma.length; column++)
          (inkChannels[row] - paperChannels[row]) *
              (((row == column) ? 1 : 0) - (2 * luma[column])),
        0,
        inkChannels[row] * maxChannel,
      ],
      ...<double>[0, 0, 0, 1, 0],
    ];
  }

  /// What [drawingFilter] makes of [color], for what is drawn outside of it.
  @visibleForTesting
  static Color filtered(Color color) {
    final List<double> matrix = _filterMatrix();
    final List<double> channels = <double>[color.r, color.g, color.b];

    double channel(int row) {
      double value = matrix[(row * 5) + 4] / 255;

      for (int column = 0; column < channels.length; column++) {
        value += matrix[(row * 5) + column] * channels[column];
      }

      return math.min(1, math.max(0, value));
    }

    return Color.from(
      alpha: color.a,
      red: channel(0),
      green: channel(1),
      blue: channel(2),
    );
  }
}
