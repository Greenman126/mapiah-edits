// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_options_panel.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A file open in the window.
class MPStyleTab {
  final String name;
  final bool isActive;
  final bool hasUnsavedChanges;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const MPStyleTab({
    required this.name,
    required this.isActive,
    required this.hasUnsavedChanges,
    required this.onTap,
    required this.onClose,
  });
}

/// The window's menu, its files and what is always at hand, in one row
/// instead of an app bar over a tab bar.
class MPStyleTopBar extends StatelessWidget {
  final Widget menu;
  final List<MPStyleTab> tabs;

  /// The drawing of the active tab, if it is one.
  final TH2FileEditController? controller;
  final MPStyleCommand save;
  final VoidCallback onShowProject;

  /// Over the drawing, as separate groups with the page between them.
  final bool isFloating;

  const MPStyleTopBar({
    required this.menu,
    required this.tabs,
    required this.controller,
    required this.save,
    required this.onShowProject,
    this.isFloating = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;
    final TH2FileEditController? controller = this.controller;
    final bool isNarrow = metrics.isCompact;
    final Widget files = isFloating && tabs.isNotEmpty
        ? _tab(
            scope,
            tabs.firstWhere(
              (MPStyleTab tab) => tab.isActive,
              orElse: () => tabs.first,
            ),
          )
        : MPStyleStrip(
            children: <Widget>[
              for (final MPStyleTab tab in tabs) _tab(scope, tab),
            ],
          );
    final Widget actions = Observer(
      /// Not under this name, as without a drawing nothing here changes.
      warnWhenNoObservables: false,
      builder: (_) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (controller != null) ...<Widget>[
            MPStyleButton(MPStyleCommands(controller).undo),
            MPStyleButton(MPStyleCommands(controller).redo),
          ],
          if (!isNarrow) MPStyleButton(save),
          MPStyleButton(
            key: const ValueKey<String>('MPStyleOptionsButton'),
            MPStyleCommand(
              id: 'view',
              label: mpLocator.appLocalizations.interfaceStyleViewAndStyle,
              icon: Icons.dashboard_customize_outlined,
              onTap: () => showMPStyleOptions(
                context,
                controller: controller,
                onShowProject: onShowProject,
              ),
            ),
          ),
        ],
      ),
    );
    final Widget menuButton = SizedBox.square(
      dimension: metrics.button,
      child: menu,
    );

    if (isFloating) {
      return Padding(
        padding: EdgeInsets.all(metrics.gap),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: MPStylePill(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      menuButton,
                      Flexible(child: files),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(width: metrics.gap),
            MPStylePill(child: actions),
          ],
        ),
      );
    }

    return Material(
      color: scope.theme.bar,
      child: Container(
        height: metrics.button + (6 * metrics.scale),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scope.theme.line)),
        ),
        child: Row(
          children: <Widget>[
            menuButton,
            if (!isNarrow)
              MPStyleButton(
                MPStyleCommand(
                  id: 'project',
                  label: mpLocator.appLocalizations.interfaceStyleProjectFiles,
                  icon: Icons.account_tree_outlined,
                  onTap: onShowProject,
                ),
              ),
            SizedBox(width: metrics.gap / 2),
            Expanded(child: files),
            actions,
          ],
        ),
      ),
    );
  }

  Widget _tab(MPStyleScope scope, MPStyleTab tab) {
    final MPStyleMetrics metrics = scope.metrics;
    final bool isShownActive = tab.isActive && !isFloating;

    return Semantics(
      selected: tab.isActive,
      button: true,
      child: Material(
        color: isShownActive ? scope.theme.panel : Colors.transparent,
        borderRadius: BorderRadius.circular(8 * metrics.scale),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tab.onTap,
          child: SizedBox(
            height: metrics.button,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(width: metrics.gap),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 180 * metrics.scale),
                    child: Text(
                      tab.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scope.theme.onBar,
                        fontSize: metrics.text,
                        fontWeight: tab.isActive
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
                if (tab.hasUnsavedChanges)
                  Padding(
                    padding: EdgeInsets.only(left: 6 * metrics.scale),
                    child: Tooltip(
                      message: mpLocator
                          .appLocalizations
                          .interfaceStyleUnsavedChanges,
                      child: Icon(
                        Icons.circle,
                        size: 9 * metrics.scale,
                        color: scope.theme.onBar,
                      ),
                    ),
                  ),
                if (isFloating)
                  SizedBox(width: metrics.gap * 1.5)
                else
                  MPStyleButton(
                    MPStyleCommand(
                      id: 'closeTab',
                      label: mpLocator.appLocalizations
                          .interfaceStyleCloseNamed(tab.name),
                      icon: Icons.close,
                      onTap: tab.onClose,
                    ),
                    width: 30 * metrics.scale,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
