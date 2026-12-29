// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:material_ui/material_ui.dart';

/// The small bar over the bottom of the drawing with the choices of the tool
/// in use. Its buttons are large enough for a finger. Put it in the stack of
/// the drawing, or with [isInColumn] in a column at its bottom.
class MPQuickDrawingBar extends StatelessWidget {
  static const double _margin = 12;
  static const double _padding = 4;
  static const double _elevation = 3;

  final List<Widget> children;
  final bool isInColumn;

  const MPQuickDrawingBar({
    required this.children,
    this.isInColumn = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) => isInColumn
      ? Padding(
          padding: const EdgeInsets.fromLTRB(_margin, 0, _margin, _margin),
          child: _bar(context),
        )
      : Positioned(
          left: _margin,
          right: _margin,
          bottom: _margin,
          child: _bar(context),
        );

  Widget _bar(BuildContext context) => Align(
    heightFactor: 1,
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      elevation: _elevation,
      borderRadius: BorderRadius.circular(MPQuickDrawingChoice.size / 2),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(_padding),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ),
    ),
  );
}

/// A button of [MPQuickDrawingBar]: its icon and, if there is one, its label.
class MPQuickDrawingChoice extends StatelessWidget {
  /// The least size that is easy to touch.
  static const double size = 48;
  static const double _iconSize = 22;
  static const double _gap = 6;
  static const double _sidePadding = 12;

  final TH2FileEditController controller;
  final IconData icon;
  final String? label;
  final String tooltip;
  final bool isOn;
  final VoidCallback onTap;

  /// Replaces the icon, such as with a dot of the size of the brush.
  final double? dotDiameter;

  const MPQuickDrawingChoice({
    required this.controller,
    required this.icon,
    required this.tooltip,
    required this.isOn,
    required this.onTap,
    this.label,
    this.dotDiameter,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color foreground = isOn ? colors.onPrimary : colors.onSurfaceVariant;
    final double? diameter = dotDiameter;
    final String? text = label;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: isOn,
        label: tooltip,
        excludeSemantics: true,
        onTap: _choose,
        child: Material(
          color: isOn ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(size / 2),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _choose,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: size,
                minWidth: size,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: (text == null) ? 0 : _sidePadding,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (diameter == null)
                      Icon(icon, size: _iconSize, color: foreground)
                    else
                      Container(
                        width: diameter,
                        height: diameter,
                        decoration: BoxDecoration(
                          color: foreground,
                          shape: BoxShape.circle,
                        ),
                      ),
                    if (text != null) ...<Widget>[
                      const SizedBox(width: _gap),
                      Text(text, style: TextStyle(color: foreground)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The keys keep going to the drawing.
  void _choose() {
    onTap();
    controller.activeFocusNode.requestFocus();
  }
}

/// Between the groups of choices of [MPQuickDrawingBar].
class MPQuickDrawingDivider extends StatelessWidget {
  static const double _height = 28;
  static const double _margin = 4;

  const MPQuickDrawingDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: _height,
    margin: const EdgeInsets.symmetric(horizontal: _margin),
    color: Theme.of(context).colorScheme.outlineVariant,
  );
}
