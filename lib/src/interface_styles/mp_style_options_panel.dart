// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_controller.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals_controller.dart';
import 'package:material_ui/material_ui.dart';

/// How the window looks: the style, the size of the buttons and what the
/// drawing shows.
class MPStyleOptionsPanel extends StatelessWidget {
  final TH2FileEditController? controller;
  final VoidCallback? onShowProject;

  const MPStyleOptionsPanel({this.controller, this.onShowProject, super.key});

  @override
  Widget build(BuildContext context) {
    return Observer(
      builder: (_) {
        final MPStyleScope scope = MPStyleScope.of(context);
        final MPStyleMetrics metrics = scope.metrics;
        final TextStyle text = TextStyle(
          color: scope.theme.onBar,
          fontSize: metrics.text,
        );
        final TextStyle soft = TextStyle(
          color: scope.theme.onBarSoft,
          fontSize: metrics.smallText,
        );
        final TH2FileEditController? controller = this.controller;

        Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
            MergeSemantics(
              child: InkWell(
                onTap: () => onChanged(!value),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: metrics.button),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: metrics.gap * 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(child: Text(label, style: text)),
                        Switch(value: value, onChanged: onChanged),
                      ],
                    ),
                  ),
                ),
              ),
            );

        return SingleChildScrollView(
          padding: EdgeInsets.only(bottom: metrics.gap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final MPInterfaceStyle style in MPInterfaceStyle.offered)
                Semantics(
                  button: true,
                  selected: style == scope.style,
                  child: InkWell(
                    key: ValueKey<String>('MPInterfaceStyle|${style.name}'),
                    onTap: () {
                      Navigator.of(context).pop();
                      MPInterfaceStyles.current = style;
                      if (!style.isClassic) {
                        MPGuides.startTutorialOnce();
                      }
                    },
                    child: Container(
                      constraints: BoxConstraints(minHeight: metrics.button),
                      color: (style == scope.style)
                          ? scope.theme.accent.withValues(alpha: 0.14)
                          : null,
                      padding: EdgeInsets.symmetric(
                        horizontal: metrics.gap * 2,
                        vertical: metrics.gap / 2,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            style.icon,
                            size: metrics.icon,
                            color: scope.theme.onBar,
                          ),
                          SizedBox(width: metrics.gap * 1.5),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  style.label,
                                  style: text.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(style.description, style: soft),
                              ],
                            ),
                          ),
                          if (style == scope.style)
                            Icon(
                              Icons.check,
                              size: metrics.icon,
                              color: scope.theme.onBar,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              Divider(color: scope.theme.line),
              if (controller != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: metrics.gap),
                    child: MPStyleButton(
                      MPStyleCommand(
                        id: 'suggestWalls',
                        label: MPStyleCommands(controller).suggestWalls.label,
                        icon: MPStyleCommands(controller).suggestWalls.icon,
                        onTap: () {
                          Navigator.of(context).pop();
                          controller.suggestedWallsController.toggle();
                        },
                      ),
                      shape: MPStyleButtonShape.chip,
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: metrics.gap * 2),
                child: Text(
                  mpLocator.appLocalizations.interfaceStyleSize(
                    (MPInterfaceStyles.userScale * 100).round(),
                  ),
                  style: text,
                ),
              ),
              Slider(
                value: MPInterfaceStyles.userScale,
                min: MPInterfaceStyles.minScale,
                max: MPInterfaceStyles.maxScale,
                divisions: 12,
                onChanged: (double value) =>
                    MPInterfaceStyles.userScale = value,
              ),
              toggle(
                mpLocator.appLocalizations.mpDarkTheme,
                MPDarkTheme.isOn(context),
                (bool value) => MPDarkTheme.choice = value
                    ? MPAppTheme.dark
                    : MPAppTheme.light,
              ),
              if (MPDarkTheme.isOn(context))
                toggle(
                  mpLocator
                      .appLocalizations
                      .mpSettingsSettingTH2EditDarkDrawing,
                  MPDarkTheme.isDrawingDark,
                  (bool value) => MPDarkTheme.isDrawingDark = value,
                ),
              toggle(
                mpLocator.appLocalizations.interfaceStyleOptionFinishedLook,
                MPInterfaceStyles.isFinishedLook,
                (bool value) => MPInterfaceStyles.isFinishedLook = value,
              ),
              if (controller != null)
                toggle(
                  mpLocator
                      .appLocalizations
                      .mpSettingsSettingTH2EditClipAtScrapBorder,
                  MPStyleCommands(controller).clip.isOn,
                  (_) => controller.toggleClipAtScrapBorderSetting(),
                ),
              if (controller != null)
                toggle(
                  MPStyleCommands(controller).wallWarnings.label,
                  MPStyleCommands(controller).wallWarnings.isOn,
                  (_) => controller.wallCheckController.toggleSetting(),
                ),
              if (controller != null)
                toggle(
                  MPStyleCommands(controller).neighboringScraps.label,
                  MPStyleCommands(controller).neighboringScraps.isOn,
                  (_) => MPNeighboringScrapsController.toggleSetting(),
                ),
              if (controller != null)
                toggle(
                  MPStyleCommands(controller).scrapTotals.label,
                  MPStyleCommands(controller).scrapTotals.isOn,
                  (_) => MPScrapTotalsController.toggleSetting(),
                ),
              toggle(
                mpLocator.appLocalizations.interfaceStyleOptionMagnifier,
                MPInterfaceStyles.isLoupeOn,
                (bool value) => MPInterfaceStyles.isLoupeOn = value,
              ),
              if (controller != null)
                toggle(
                  mpLocator.appLocalizations.interfaceStyleOptionSnap,
                  MPStyleCommands(controller).snap.isOn,
                  (_) => controller.toggleEnableSnapSetting(),
                ),
              toggle(
                mpLocator.appLocalizations.interfaceStyleOptionFingersDraw,
                MPInterfaceStyles.isFingerDrawing,
                (bool value) => MPInterfaceStyles.isFingerDrawing = value,
              ),
              toggle(
                mpLocator.appLocalizations.interfaceStyleOptionLeftHanded,
                MPInterfaceStyles.isLeftHanded,
                (bool value) => MPInterfaceStyles.isLeftHanded = value,
              ),
              if (!scope.style.isClassic && (controller != null))
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: metrics.gap),
                    child: MPStyleButton(
                      key: const ValueKey<String>('MPTutorialButton'),
                      MPStyleCommand(
                        id: 'tutorial',
                        label:
                            mpLocator.appLocalizations.interfaceGuideTutorial,
                        icon: Icons.school_outlined,
                        onTap: () {
                          Navigator.of(context).pop();
                          MPGuides.startTutorial();
                        },
                      ),
                      shape: MPStyleButtonShape.chip,
                    ),
                  ),
                ),
              if (controller != null)
                for (final MPStyleCommand command in <MPStyleCommand>[
                  MPStyleCommands(controller).exportPicture,
                  MPStyleCommands(controller).compare,
                ])
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: metrics.gap),
                      child: MPStyleButton(
                        MPStyleCommand(
                          id: command.id,
                          label: command.label,
                          icon: command.icon,
                          onTap: () {
                            Navigator.of(context).pop();
                            command.onTap!();
                          },
                        ),
                        shape: MPStyleButtonShape.chip,
                      ),
                    ),
                  ),
              if (onShowProject != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: metrics.gap),
                    child: MPStyleButton(
                      MPStyleCommand(
                        id: 'project',
                        label: mpLocator
                            .appLocalizations
                            .interfaceStyleProjectFiles,
                        icon: Icons.account_tree_outlined,
                        onTap: () {
                          Navigator.of(context).pop();
                          onShowProject!();
                        },
                      ),
                      shape: MPStyleButtonShape.chip,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

void showMPStyleOptions(
  BuildContext context, {
  TH2FileEditController? controller,
  VoidCallback? onShowProject,
}) => showMPStylePanel(
  context,
  title: mpLocator.appLocalizations.interfaceStyleView,
  builder: (_) =>
      MPStyleOptionsPanel(controller: controller, onShowProject: onShowProject),
);
