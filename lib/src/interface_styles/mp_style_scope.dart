// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The colors and sizes for the widgets below it.
class MPStyleScope extends InheritedWidget {
  final MPInterfaceStyle style;
  final MPStyleMetrics metrics;
  final bool isDark;

  const MPStyleScope({
    required this.style,
    required this.metrics,
    required this.isDark,
    required super.child,
    super.key,
  });

  MPStyleTheme get theme => MPStyleTheme.of(style, isDark: isDark);

  static MPStyleScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MPStyleScope>()!;

  /// [child] with the style in use, for the root of a window and for routes,
  /// which are outside of it.
  static Widget around(Widget child) => Observer(
    builder: (BuildContext context) {
      final MPInterfaceStyle style = MPInterfaceStyles.current;
      final bool isDark = MPDarkTheme.isOn(context);

      return MPStyleScope(
        style: style,
        isDark: isDark,
        metrics: MPStyleMetrics.forSize(MediaQuery.sizeOf(context)),
        child: Theme(
          data: MPStyleTheme.of(
            style,
            isDark: isDark,
          ).themeData(Theme.of(context)),
          child: child,
        ),
      );
    },
  );

  @override
  bool updateShouldNotify(MPStyleScope oldWidget) =>
      (style != oldWidget.style) ||
      (isDark != oldWidget.isDark) ||
      (metrics.size != oldWidget.metrics.size) ||
      (metrics.isTouch != oldWidget.metrics.isTouch) ||
      (metrics.scale != oldWidget.metrics.scale);
}
