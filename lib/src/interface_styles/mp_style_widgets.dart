// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter/gestures.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_theme.dart';
import 'package:material_ui/material_ui.dart';

/// How a button of [MPStyleButton] is laid out.
enum MPStyleButtonShape {
  /// The label under the icon.
  tool,

  /// The label beside the icon.
  chip,

  /// No label, only for icons that everybody knows: undo, zoom, menu.
  icon,
}

/// A button for an [MPStyleCommand].
class MPStyleButton extends StatelessWidget {
  final MPStyleCommand command;
  final MPStyleButtonShape shape;

  /// Overrides the shape's own width.
  final double? width;

  const MPStyleButton(
    this.command, {
    this.shape = MPStyleButtonShape.icon,
    this.width,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleTheme theme = scope.theme;
    final MPStyleMetrics metrics = scope.metrics;
    final Color foreground = command.isOn
        ? theme.onAccent
        : (command.isEnabled
              ? theme.onBar
              : theme.onBar.withValues(alpha: 0.45));
    final Widget icon = Icon(
      command.icon,
      size: metrics.icon,
      color: foreground,
    );
    final TextStyle textStyle = TextStyle(
      color: foreground,
      fontSize: metrics.smallText,
      height: 1.1,
      fontWeight: command.isOn ? FontWeight.w600 : FontWeight.w500,
    );
    final Widget content = switch (shape) {
      MPStyleButtonShape.icon => Center(child: icon),
      MPStyleButtonShape.tool => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          icon,
          SizedBox(height: 2 * metrics.scale),
          Text(
            command.label,
            style: textStyle,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      MPStyleButtonShape.chip => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          icon,
          SizedBox(width: 6 * metrics.scale),
          Flexible(
            child: Text(
              command.label,
              style: textStyle.copyWith(fontSize: metrics.text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    };
    final (double? boxWidth, double boxHeight) = switch (shape) {
      MPStyleButtonShape.icon => (width ?? metrics.button, metrics.button),
      MPStyleButtonShape.tool => (
        width ?? (metrics.isTouch ? 64 : 60) * metrics.scale,
        (metrics.isTouch ? 60 : 50) * metrics.scale,
      ),
      MPStyleButtonShape.chip => (width, metrics.button),
    };

    return MPGuideHighlight(
      id: command.id,
      child: Tooltip(
        message: command.tooltip,
        waitDuration: const Duration(milliseconds: 500),
        child: Semantics(
          button: true,
          enabled: command.isEnabled,
          toggled: command.isOn,
          label: command.label,
          excludeSemantics: true,
          onTap: command.onTap,
          child: Material(
            color: command.isOn ? theme.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(8 * metrics.scale),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: command.onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: boxHeight,
                  minWidth: boxWidth ?? 0,
                  maxWidth: boxWidth ?? double.infinity,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: switch (shape) {
                      MPStyleButtonShape.chip => 10 * metrics.scale,
                      MPStyleButtonShape.tool => 2 * metrics.scale,
                      MPStyleButtonShape.icon => 0,
                    },
                  ),
                  child: SizedBox(
                    height: (shape == MPStyleButtonShape.tool)
                        ? null
                        : boxHeight,
                    child: (shape == MPStyleButtonShape.tool)
                        ? Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: 4 * metrics.scale,
                            ),
                            child: content,
                          )
                        : content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays things in a row or a column that scrolls when they don't fit, also
/// by dragging it with the mouse and with an upright wheel.
class MPStyleStrip extends StatefulWidget {
  final Axis axis;
  final List<Widget> children;
  final MainAxisAlignment alignment;

  const MPStyleStrip({
    required this.children,
    this.axis = Axis.horizontal,
    this.alignment = MainAxisAlignment.start,
    super.key,
  });

  @override
  State<MPStyleStrip> createState() => _MPStyleStripState();
}

class _MPStyleStripState extends State<MPStyleStrip> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isRow = widget.axis == Axis.horizontal;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => Listener(
        onPointerSignal: isRow ? _onPointerSignal : null,
        child: ScrollConfiguration(
          behavior: const MaterialScrollBehavior().copyWith(
            scrollbars: false,
            dragDevices: PointerDeviceKind.values.toSet(),
          ),
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: widget.axis,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: (isRow && constraints.hasBoundedWidth)
                    ? constraints.maxWidth
                    : 0,
                minHeight: (!isRow && constraints.hasBoundedHeight)
                    ? constraints.maxHeight
                    : 0,
              ),
              child: Flex(
                direction: widget.axis,
                mainAxisAlignment: widget.alignment,
                children: widget.children,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if ((event is! PointerScrollEvent) || !_scrollController.hasClients) {
      return;
    }

    final double delta = (event.scrollDelta.dx != 0)
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;

    _scrollController.jumpTo(
      (_scrollController.offset + delta).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      ),
    );
  }
}

/// A floating group of controls over the drawing.
class MPStylePill extends StatelessWidget {
  final Widget child;

  const MPStylePill({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);

    return Material(
      color: scope.theme.bar,
      elevation: 3,
      borderRadius: BorderRadius.circular(12 * scope.metrics.scale),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// Opens [child] as a sheet from the bottom on a phone and as a panel at
/// the side anywhere else, over the page but without darkening it.
Future<void> showMPStylePanel(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext context) builder,
  bool isTall = false,
}) {
  final MPStyleScope scope = MPStyleScope.of(context);
  final MPStyleMetrics metrics = scope.metrics;
  final bool isSheet = metrics.isCompact;
  final Widget panel = MPStyleScope.around(
    _MPStylePanel(title: title, isTall: isTall, builder: builder),
  );

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: mpLocator.appLocalizations.interfaceStyleCloseNamed(title),
    barrierColor: Colors.black.withValues(alpha: 0.12),
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (BuildContext context, _, _) {
      final Size size = MediaQuery.sizeOf(context);

      return SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
            left: isSheet ? 0 : metrics.gap,
            right: isSheet ? 0 : metrics.gap,
            top: metrics.gap,
          ),
          child: Align(
            alignment: isSheet
                ? Alignment.bottomCenter
                : (MPInterfaceStyles.isLeftHanded
                      ? Alignment.topLeft
                      : Alignment.topRight),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isSheet
                    ? size.width
                    : (isTall ? 420 : 340) * metrics.scale,
                maxHeight: isSheet ? size.height * 0.72 : size.height,
              ),
              child: panel,
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, Animation<double> animation, _, Widget child) =>
        FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: isSheet ? const Offset(0, 0.06) : const Offset(0.02, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
  );
}

class _MPStylePanel extends StatelessWidget {
  final String title;
  final bool isTall;
  final Widget Function(BuildContext context) builder;

  const _MPStylePanel({
    required this.title,
    required this.isTall,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;

    return Material(
      color: scope.theme.panel,
      elevation: 8,
      borderRadius: BorderRadius.circular(14 * metrics.scale),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: isTall ? MainAxisSize.max : MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(width: 16 * metrics.scale),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: scope.theme.onBar,
                    fontSize: 16 * metrics.scale,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              MPStyleButton(
                MPStyleCommand(
                  id: 'closePanel',
                  label: mpLocator.appLocalizations.interfaceStyleClose,
                  icon: Icons.close,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
          Flexible(
            fit: isTall ? FlexFit.tight : FlexFit.loose,
            child: Builder(builder: builder),
          ),
        ],
      ),
    );
  }
}
