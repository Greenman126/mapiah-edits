// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:material_ui/material_ui.dart';

class MPTileWidget extends StatefulWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? textColor;
  final Color? iconColor;
  final Color? backgroundColor;
  late final EdgeInsetsGeometry contentPadding;
  final bool dense;

  MPTileWidget({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.textColor,
    this.iconColor,
    this.backgroundColor,
    EdgeInsetsGeometry? contentPadding,
    this.dense = false,
  }) : super() {
    this.contentPadding =
        contentPadding ??
        EdgeInsets.symmetric(
          horizontal: mpTileWidgetEdgeInset,
          vertical: dense ? mpTileWidgetEdgeInsetDense : mpTileWidgetEdgeInset,
        );
  }

  @override
  State<MPTileWidget> createState() => _MPTileWidgetState();
}

class _MPTileWidgetState extends State<MPTileWidget> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    final Color hoverColor =
        widget.backgroundColor?.withAlpha(mpTileWidgetOnHoverAlpha) ??
        Colors.grey.withAlpha(mpTileWidgetOnHoverAlpha);

    /// Set where fingers press, which need taller rows.
    final double? minHeight = ListTileTheme.of(context).minTileHeight;
    final Widget title = DefaultTextStyle(
      style: DefaultTextStyle.of(context).style,
      child: Text(
        widget.title,
        style: widget.textColor != null
            ? TextStyle(color: widget.textColor)
            : null,
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      child: InkWell(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 20),
          color: isHovered ? hoverColor : widget.backgroundColor,
          padding: widget.contentPadding,
          constraints: (minHeight == null)
              ? null
              : BoxConstraints(minHeight: minHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: widget.dense
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  if (widget.leading != null)
                    IconTheme(
                      data: IconThemeData(color: widget.iconColor),
                      child: widget.leading!,
                    ),
                  if (widget.leading != null)
                    const SizedBox(width: mpButtonSpace),
                  if (MPInterfaceStyles.isClassic)
                    title
                  else
                    Flexible(child: title),
                  if (widget.trailing != null)
                    IconTheme(
                      data: IconThemeData(color: widget.iconColor),
                      child: widget.trailing!,
                    ),
                ],
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(height: mpButtonSpace),
                DefaultTextStyle(
                  style: DefaultTextStyle.of(context).style,
                  child: Text(
                    widget.subtitle!,
                    style: widget.textColor != null
                        ? TextStyle(color: widget.textColor)
                        : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
