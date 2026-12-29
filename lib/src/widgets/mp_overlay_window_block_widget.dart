// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/widgets/types/mp_overlay_window_block_type.dart';
import 'package:material_ui/material_ui.dart';

class MPOverlayWindowBlockWidget extends StatelessWidget {
  final List<Widget> children;
  final MPOverlayWindowBlockType overlayWindowBlockType;
  final EdgeInsetsGeometry? padding;
  final String? title;

  const MPOverlayWindowBlockWidget({
    super.key,
    this.title,
    required this.children,
    required this.overlayWindowBlockType,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    late final Color? iconColor;
    late final Color? textColor;
    late final Color? tileColor;

    double elevation = 0;

    switch (overlayWindowBlockType) {
      case MPOverlayWindowBlockType.choices:
        iconColor = colorScheme.onTertiaryFixed;
        textColor = colorScheme.onTertiaryFixed;
        tileColor = colorScheme.tertiaryFixed;
        elevation = mpOverlayWindowBlockElevation;
      case MPOverlayWindowBlockType.choiceSet:
        iconColor = colorScheme.onTertiaryContainer;
        textColor = colorScheme.onTertiaryContainer;
        tileColor = colorScheme.tertiaryContainer;
      case MPOverlayWindowBlockType.choiceUnset:
        iconColor = colorScheme.onSurfaceVariant;
        textColor = colorScheme.onSurfaceVariant;
        tileColor = colorScheme.surfaceContainer;
        elevation = mpOverlayWindowBlockElevation;
        elevation = mpOverlayWindowBlockElevation;
      case MPOverlayWindowBlockType.main:

        /// In a dark scheme [ColorScheme.primary] is light.
        final bool isDark = colorScheme.brightness == Brightness.dark;

        iconColor = isDark ? colorScheme.onSurface : colorScheme.onPrimary;
        textColor = iconColor;
        tileColor = isDark
            ? colorScheme.surfaceContainerLow
            : colorScheme.primary;
        elevation = mpOverlayWindowBlockElevation;
      case MPOverlayWindowBlockType.secondary:
        iconColor = colorScheme.onSecondaryContainer;
        textColor = colorScheme.onSecondaryContainer;
        tileColor = colorScheme.secondaryContainer;
        elevation = mpOverlayWindowBlockElevation;
      case MPOverlayWindowBlockType.secondarySet:
        iconColor = colorScheme.onSecondaryFixedVariant;
        textColor = colorScheme.onSecondaryFixedVariant;
        tileColor = colorScheme.secondaryFixed;
      case MPOverlayWindowBlockType.secondarySetMixed:
        iconColor = colorScheme.onSecondaryFixed;
        textColor = colorScheme.onSecondaryFixed;
        tileColor = colorScheme.secondaryFixedDim;
      case MPOverlayWindowBlockType.secondarySetUnsupported:
        iconColor = colorScheme.onSecondary;
        textColor = colorScheme.onSecondary;
        tileColor = colorScheme.secondary;
      case MPOverlayWindowBlockType.secondaryUnset:
        iconColor = colorScheme.onSurfaceVariant;
        textColor = colorScheme.onSurfaceVariant;
        tileColor = colorScheme.surfaceContainer;
        elevation = mpOverlayWindowBlockElevation;
    }

    final List<Widget> content = [
      if ((title != null) && title!.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(
            bottom: mpButtonSpace,
            top: mpOverlayWindowPadding,
            left: mpOverlayWindowPadding,
            right: mpOverlayWindowPadding,
          ),
          child: Text(
            title!,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: textColor, fontWeight: FontWeight.bold),
          ),
        ),
      ...children,
    ];

    return Container(
      /// Including the margins below to reserve space to show the shadow
      /// resultant of using elevation > 0.
      margin: const EdgeInsets.only(left: 2, top: 2, bottom: 7, right: 6),
      child: Material(
        color: tileColor,
        elevation: elevation,
        borderRadius: BorderRadius.circular(mpOverlayWindowBlockCornerRadius),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: textColor),
          child: IconTheme(
            data: IconThemeData(color: iconColor),
            child: Padding(
              padding: padding ?? const EdgeInsets.all(0),
              child: _withVisibleControls(
                context,
                color: textColor,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The circles and the boxes that are chosen have by default the color for a
  /// light background, which can't be seen on the dark block.
  Widget _withVisibleControls(
    BuildContext context, {
    required Color? color,
    required Widget child,
  }) {
    if (MPInterfaceStyles.isClassic ||
        (overlayWindowBlockType != MPOverlayWindowBlockType.main)) {
      return child;
    }

    final ThemeData theme = Theme.of(context);

    return Theme(
      data: theme.copyWith(
        radioTheme: theme.radioTheme.copyWith(
          fillColor: WidgetStatePropertyAll<Color?>(color),
        ),
        checkboxTheme: theme.checkboxTheme.copyWith(
          side: BorderSide(color: color ?? Colors.white, width: 2),
        ),
      ),
      child: child,
    );
  }
}
