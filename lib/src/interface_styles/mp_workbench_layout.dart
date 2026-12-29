// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_styled_editor.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Everything visible and always in the same place: tools on one side, all
/// the symbols with their pictures on the other, nothing over the drawing.
///
/// From CommandMaps (Scarr, Cockburn, Gutwin and Bunt, CHI 2012): with a
/// flat, stable layout the hand remembers where things are.
class MPWorkbenchLayout extends StatelessWidget {
  final TH2FileEditController controller;
  final Widget page;

  const MPWorkbenchLayout({
    required this.controller,
    required this.page,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;
    final bool isPhoneUpright = metrics.isCompact && !metrics.isShort;

    /// The symbols stay open beside the drawing where they leave it most of
    /// the window.
    final bool hasPalette = metrics.width >= 960;
    final Widget pageWithFinish = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        page,
        Positioned(
          left: 0,
          right: 0,
          bottom: metrics.gap * 1.5,
          child: Center(child: MPFinishLineButton(controller: controller)),
        ),
      ],
    );

    if (isPhoneUpright) {
      return Column(
        children: <Widget>[
          Expanded(child: pageWithFinish),
          _statusBar(scope, isPhone: true),
          _SelectionOrFavorites(controller: controller),
          Material(
            color: scope.theme.bar,
            child: Observer(
              builder: (_) => MPStyleStrip(
                alignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  for (final MPStyleCommand tool in MPStyleCommands(
                    controller,
                  ).tools)
                    MPStyleButton(
                      tool,
                      shape: MPStyleButtonShape.tool,
                      width: mpStylePhoneToolWidth * scope.metrics.scale,
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final Widget rail = _rail(context, scope, hasPalette: hasPalette);
    final Widget? palette = hasPalette ? _palette(scope) : null;
    final bool isMirrored = MPInterfaceStyles.isLeftHanded;

    return Column(
      children: <Widget>[
        Expanded(
          child: Row(
            children: <Widget>[
              if (isMirrored) ?palette else rail,
              Expanded(
                child: Column(
                  children: <Widget>[
                    Expanded(child: pageWithFinish),
                    if (!hasPalette && !metrics.isShort)
                      _SelectionOrFavorites(controller: controller),
                  ],
                ),
              ),
              if (isMirrored) rail else ?palette,
            ],
          ),
        ),
        if (!metrics.isShort) _statusBar(scope, isPhone: false),
      ],
    );
  }

  Widget _rail(
    BuildContext context,
    MPStyleScope scope, {
    required bool hasPalette,
  }) {
    final MPStyleMetrics metrics = scope.metrics;

    return Material(
      color: scope.theme.bar,
      child: Container(
        width: 72 * metrics.scale,
        decoration: BoxDecoration(
          border: Border.symmetric(
            vertical: BorderSide(color: scope.theme.line),
          ),
        ),
        child: Observer(
          builder: (_) {
            final MPStyleCommands commands = MPStyleCommands(controller);

            Widget button(MPStyleCommand command) => Padding(
              padding: EdgeInsets.symmetric(vertical: 1 * metrics.scale),
              child: MPStyleButton(
                command,
                shape: MPStyleButtonShape.tool,
                width: 66 * metrics.scale,
              ),
            );

            return MPStyleStrip(
              axis: Axis.vertical,
              children: <Widget>[
                if (!hasPalette)
                  button(
                    MPStyleCommand(
                      id: 'allSymbols',
                      label: mpLocator.appLocalizations.interfaceStyleSymbols,
                      icon: Icons.apps,
                      onTap: () => showMPSymbolBrowser(context, controller),
                    ),
                  ),
                ...commands.tools.map(button),
                Divider(color: scope.theme.line, height: metrics.gap * 1.5),
                if (metrics.isShort && commands.hasSelection)
                  button(
                    MPStyleCommand(
                      id: 'actions',
                      label: mpLocator
                          .appLocalizations
                          .interfaceStyleActionActions,
                      icon: Icons.more_horiz,
                      onTap: () => _showActions(context),
                    ),
                  ),
                button(commands.zoomToFit),
                button(commands.addScrap),
                button(commands.addImage),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showActions(BuildContext context) => showMPStylePanel(
    context,
    title: mpLocator.appLocalizations.interfaceStyleSelection,
    builder: (BuildContext context) => SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: MPSelectionActions(
        controller: controller,
        onPicked: () => Navigator.of(context).pop(),
      ),
    ),
  );

  Widget _palette(MPStyleScope scope) {
    final MPStyleMetrics metrics = scope.metrics;

    return Material(
      color: scope.theme.panel,
      child: Container(
        width: (metrics.isExpanded ? 272 : 250) * metrics.scale,
        decoration: BoxDecoration(
          border: Border.symmetric(
            vertical: BorderSide(color: scope.theme.line),
          ),
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) => Column(
            children: <Widget>[
              Expanded(child: MPSymbolBrowser(controller: controller)),

              /// Below, so the symbols never move when something is
              /// selected.
              Observer(
                builder: (_) {
                  if (!MPStyleCommands(controller).hasSelection) {
                    return const SizedBox(width: double.infinity);
                  }

                  return Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * 0.45,
                    ),
                    decoration: BoxDecoration(
                      color: scope.theme.bar,
                      border: Border(top: BorderSide(color: scope.theme.line)),
                    ),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(metrics.gap / 2),
                      child: MPSelectionActions(controller: controller),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBar(MPStyleScope scope, {required bool isPhone}) => Material(
    color: scope.theme.bar,
    child: Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scope.theme.line)),
      ),
      child: Row(
        children: <Widget>[
          MPScrapPicker(controller: controller),
          SizedBox(width: scope.metrics.gap),
          Expanded(
            child: isPhone
                ? const SizedBox.shrink()
                : Observer(
                    builder: (_) => Text(
                      controller.statusBarMessage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scope.theme.onBarSoft,
                        fontSize: scope.metrics.smallText,
                      ),
                    ),
                  ),
          ),
          MPZoomControls(controller: controller, isShort: isPhone),
        ],
      ),
    ),
  );
}

/// The favorites, or what can be done with the selection, in a strip.
class _SelectionOrFavorites extends StatelessWidget {
  final TH2FileEditController controller;

  const _SelectionOrFavorites({required this.controller});

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);

    return Material(
      color: scope.theme.panel,
      child: Container(
        height: MPFavoritesStrip.extentOf(context),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scope.theme.line)),
        ),
        child: Observer(
          builder: (_) => MPStyleCommands(controller).hasSelection
              ? MPSelectionStrip(controller: controller)
              : MPFavoritesStrip(controller: controller),
        ),
      ),
    );
  }
}

/// What can be done with the selection, each with its name.
class MPSelectionActions extends StatelessWidget {
  final TH2FileEditController controller;
  final VoidCallback? onPicked;

  const MPSelectionActions({
    required this.controller,
    this.onPicked,
    super.key,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      final MPStyleMetrics metrics = MPStyleScope.of(context).metrics;
      final int columns = (constraints.maxWidth / (84 * metrics.scale))
          .floor()
          .clamp(2, 5);

      return Observer(
        builder: (_) => Wrap(
          children: <Widget>[
            for (final MPStyleCommand command in MPStyleCommands(
              controller,
            ).selectionActions)
              MPStyleButton(
                (onPicked == null)
                    ? command
                    : MPStyleCommand(
                        id: command.id,
                        label: command.label,
                        icon: command.icon,
                        shortcut: command.shortcut,
                        isOn: command.isOn,
                        onTap: () {
                          onPicked!();
                          command.onTap?.call();
                        },
                      ),
                shape: MPStyleButtonShape.tool,
                width: constraints.maxWidth / columns,
              ),
          ],
        ),
      );
    },
  );
}

/// [MPSelectionActions] in one row or column that scrolls.
class MPSelectionStrip extends StatelessWidget {
  final TH2FileEditController controller;
  final Axis axis;
  final MainAxisAlignment alignment;

  const MPSelectionStrip({
    required this.controller,
    this.axis = Axis.horizontal,
    this.alignment = MainAxisAlignment.start,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Observer(
    builder: (_) => MPStyleStrip(
      axis: axis,
      alignment: alignment,
      children: <Widget>[
        for (final MPStyleCommand command in MPStyleCommands(
          controller,
        ).selectionActions)
          MPStyleButton(
            command,
            shape: MPStyleButtonShape.tool,
            width: 72 * MPStyleScope.of(context).metrics.scale,
          ),
      ],
    ),
  );
}
