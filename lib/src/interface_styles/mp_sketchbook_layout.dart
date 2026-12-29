// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_styled_editor.dart';
import 'package:mapiah/src/interface_styles/mp_workbench_layout.dart';
import 'package:material_ui/material_ui.dart';

/// For a finger or a pen: few, big buttons at the edge where the hand that
/// holds the device already is, and the user's own symbols beside them.
///
/// The targets are the 9.2 mm of Parhi, Karlson and Bederson (MobileHCI
/// 2006). Nothing needs to hover, a long press or a keyboard.
class MPSketchbookLayout extends StatelessWidget {
  final TH2FileEditController controller;
  final Widget page;

  const MPSketchbookLayout({
    required this.controller,
    required this.page,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;
    final bool isLeftHanded = MPInterfaceStyles.isLeftHanded;
    final Widget pageWithControls = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        page,
        Positioned(
          left: metrics.gap,
          top: metrics.gap,
          child: MPStylePill(child: MPScrapPicker(controller: controller)),
        ),
        Positioned(
          right: metrics.gap,
          top: metrics.gap,
          child: MPStylePill(
            child: MPZoomControls(
              controller: controller,
              isShort: metrics.isCompact || metrics.isTouch,
            ),
          ),
        ),
        Positioned(
          left: metrics.gap,
          right: metrics.gap,
          bottom: metrics.gap * 1.5,
          child: Align(
            /// Under the thumb.
            alignment: isLeftHanded
                ? Alignment.centerLeft
                : Alignment.centerRight,
            heightFactor: 1,
            child: MPFinishLineButton(controller: controller),
          ),
        ),
      ],
    );

    /// Sideways, bars above and below would leave a slit to draw in.
    if (metrics.isShort) {
      final Widget tools = _bar(
        scope,
        color: scope.theme.bar,
        width: 74 * metrics.scale,
        child: _tools(metrics, Axis.vertical),
      );
      final Widget symbols = _bar(
        scope,
        color: scope.theme.panel,
        width: 80 * metrics.scale,
        child: _symbols(metrics, Axis.vertical),
      );

      return Row(
        children: <Widget>[
          if (isLeftHanded) tools else symbols,
          Expanded(child: pageWithControls),
          if (isLeftHanded) symbols else tools,
        ],
      );
    }

    return Column(
      children: <Widget>[
        Expanded(child: pageWithControls),
        _bar(
          scope,
          color: scope.theme.panel,
          height: MPFavoritesStrip.extentOf(context),
          child: _symbols(metrics, Axis.horizontal),
        ),
        _bar(
          scope,
          color: scope.theme.bar,
          child: _tools(metrics, Axis.horizontal),
        ),
      ],
    );
  }

  Widget _bar(
    MPStyleScope scope, {
    required Color color,
    required Widget child,
    double? width,
    double? height,
  }) => Material(
    color: color,
    child: SizedBox(width: width, height: height, child: child),
  );

  Widget _tools(MPStyleMetrics metrics, Axis axis) => Observer(
    builder: (_) => Padding(
      padding: EdgeInsets.all(3 * metrics.scale),
      child: MPStyleStrip(
        axis: axis,

        /// Together on a wide screen, for short ways between them.
        alignment: (metrics.isCompact || (axis == Axis.vertical))
            ? MainAxisAlignment.spaceEvenly
            : MainAxisAlignment.center,
        children: <Widget>[
          for (final MPStyleCommand tool in MPStyleCommands(controller).tools)
            MPStyleButton(
              tool,
              shape: MPStyleButtonShape.tool,
              width:
                  (metrics.isCompact ? mpStylePhoneToolWidth : 80) *
                  metrics.scale,
            ),
        ],
      ),
    ),
  );

  Widget _symbols(MPStyleMetrics metrics, Axis axis) {
    final MainAxisAlignment alignment =
        (metrics.isCompact || (axis == Axis.vertical))
        ? MainAxisAlignment.start
        : MainAxisAlignment.center;

    return Observer(
      builder: (_) => MPStyleCommands(controller).hasSelection
          ? MPSelectionStrip(
              controller: controller,
              axis: axis,
              alignment: alignment,
            )
          : MPFavoritesStrip(
              controller: controller,
              axis: axis,
              alignment: alignment,
            ),
    );
  }
}
