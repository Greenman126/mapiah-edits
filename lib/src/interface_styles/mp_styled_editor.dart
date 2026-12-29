// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_interaction_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_global_key_widget_type.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_radial_layout.dart';
import 'package:mapiah/src/interface_styles/mp_sketchbook_layout.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_wall_warnings.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_catalog.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_workbench_layout.dart';
import 'package:mapiah/src/measuring/mp_measure_widget.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals_widget.dart';
import 'package:mapiah/src/suggested_walls/mp_suggested_walls_widget.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:mapiah/src/quick_drawing/mp_scatter_brush_widgets.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:mapiah/src/widgets/mp_loupe_widget.dart';
import 'package:material_ui/material_ui.dart';

/// The drawing with the tools of the style in use around it.
class MPStyledEditor extends StatelessWidget {
  final TH2FileEditController controller;
  final Widget drawing;

  const MPStyledEditor({
    required this.controller,
    required this.drawing,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    /// The page and its windows keep the light colors of the app.
    final ThemeData pageTheme = Theme.of(context);

    return MPStyleScope.around(
      Builder(
        builder: (BuildContext context) => Focus(
          canRequestFocus: false,
          onKeyEvent: (_, KeyEvent event) {
            if ((event is! KeyDownEvent) ||
                (event.logicalKey != LogicalKeyboardKey.keyQ) ||
                MPInteractionAux.isAnyModifierPressed() ||
                (FocusManager.instance.primaryFocus?.context
                        ?.findAncestorStateOfType<EditableTextState>() !=
                    null)) {
              return KeyEventResult.ignored;
            }
            unawaited(
              showMPSymbolBrowser(context, controller, isSearchFocused: true),
            );

            return KeyEventResult.handled;
          },
          child: Builder(
            builder: (BuildContext context) {
              final MPStyleScope scope = MPStyleScope.of(context);
              final MPStyleMetrics metrics = scope.metrics;
              final Widget page = Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Theme(data: pageTheme, child: drawing),
                  Theme(
                    data: pageTheme,
                    child: MPLoupeWidget(
                      key: ValueKey<String>(
                        'MPLoupeWidget|${controller.th2FileMPID}',
                      ),
                      th2FileEditController: controller,
                    ),
                  ),

                  /// Where the windows of the snap targets and of the images
                  /// open beside.
                  for (final MPGlobalKeyWidgetType type
                      in const <MPGlobalKeyWidgetType>[
                        MPGlobalKeyWidgetType.changeImageButton,
                        MPGlobalKeyWidgetType.snapTargetsButton,
                      ])
                    Positioned(
                      right: 0,
                      top: 60,
                      child: SizedBox.square(
                        key: controller
                            .overlayWindowController
                            .globalKeyWidgetKeyByType[type],
                        dimension: 1,
                      ),
                    ),
                  Theme(data: pageTheme, child: _cards(context, scope)),
                ],
              );

              /// Under what Sketchbook has in the corners.
              final double top = (scope.style == MPInterfaceStyle.workbench)
                  ? metrics.gap
                  : metrics.button + (metrics.gap * 2);
              final Widget pageWithGuide = Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  page,
                  if (scope.style != MPInterfaceStyle.radial)
                    Positioned(
                      left: metrics.gap,
                      right: metrics.gap,
                      top: top,
                      child: Align(
                        alignment: Alignment.topLeft,
                        heightFactor: 1,
                        child: MPStyleWallWarnings(controller: controller),
                      ),
                    ),
                  Observer(
                    builder: (_) => Positioned.fill(
                      left: metrics.gap,
                      right: metrics.gap,
                      bottom: metrics.gap,

                      /// Under the warnings, where there are any.
                      top:
                          top +
                          (controller
                                  .wallCheckController
                                  .wallCheck
                                  .problems
                                  .isEmpty
                              ? 0
                              : metrics.button + metrics.gap),
                      child: MPGuideCard(
                        key: ValueKey<String>(
                          'MPGuideCard|${controller.th2FileMPID}',
                        ),
                        controller: controller,
                      ),
                    ),
                  ),
                ],
              );

              return switch (scope.style) {
                MPInterfaceStyle.sketchbook => MPSketchbookLayout(
                  controller: controller,
                  page: pageWithGuide,
                ),
                MPInterfaceStyle.radial => MPRadialLayout(
                  controller: controller,
                  page: pageWithGuide,
                ),
                _ => MPWorkbenchLayout(
                  controller: controller,
                  page: pageWithGuide,
                ),
              };
            },
          ),
        ),
      ),
    );
  }

  /// What the measuring tool and the totals say. The measurements go under
  /// what the corners and the wall warnings have, and the totals beside the
  /// button that finishes a line.
  /// Whether the tool in use shows its choices at the bottom of the page.
  bool get _hasToolChoices =>
      controller.scatterBrush.isPointToolInUse ||
      (controller.isAddElementMode &&
          (controller.activeAddElementButton == MPButtonType.addFreehandLine));

  Widget _cards(BuildContext context, MPStyleScope scope) {
    final MPStyleMetrics metrics = scope.metrics;
    final double row = metrics.button + metrics.gap;

    return Stack(
      children: <Widget>[
        Observer(
          builder: (_) => MPMeasureWidget(
            th2FileEditController: controller,
            right: metrics.gap + MPGuideCard.sideRoom(context, metrics),
            top:
                metrics.gap +
                ((scope.style == MPInterfaceStyle.sketchbook) ? row * 2 : row),
          ),
        ),
        Observer(
          builder: (_) => MPSuggestedWallsWidget(
            th2FileEditController: controller,
            right: metrics.gap + MPGuideCard.sideRoom(context, metrics),
            top:
                metrics.gap +
                ((scope.style == MPInterfaceStyle.sketchbook) ? row : 0),
          ),
        ),

        /// One above the other, so none covers another on a phone.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Observer(
                builder: (_) => MPScrapTotalsWidget(
                  th2FileEditController: controller,
                  alignment: MPInterfaceStyles.isLeftHanded
                      ? Alignment.bottomRight
                      : Alignment.bottomLeft,

                  /// Over the scale bar, which the choices of a drawing tool
                  /// already keep the card away from.
                  bottom: (MPInterfaceStyles.isLeftHanded || _hasToolChoices)
                      ? metrics.gap
                      : mpLoupeBottomMargin,
                  isInColumn: true,
                ),
              ),
              MPLineFinishBar(controller: controller, isInColumn: true),
              MPScatterBrushBar(controller: controller, isInColumn: true),
            ],
          ),
        ),
      ],
    );
  }
}

/// While a line is drawn point by point, the way to end it.
class MPFinishLineButton extends StatelessWidget {
  final TH2FileEditController controller;

  const MPFinishLineButton({required this.controller, super.key});

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;

    return Observer(
      builder: (_) {
        final MPStyleCommands commands = MPStyleCommands(controller);

        if (!commands.isDrawingLine) {
          return const SizedBox.shrink();
        }

        return Material(
          color: scope.theme.accent,
          elevation: 4,
          borderRadius: BorderRadius.circular(metrics.tool / 2),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const ValueKey<String>('MPFinishLineButton'),
            onTap: commands.finishLine,
            child: Container(
              constraints: BoxConstraints(minHeight: metrics.button),
              padding: EdgeInsets.symmetric(horizontal: 18 * metrics.scale),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.check,
                    size: metrics.icon,
                    color: scope.theme.onAccent,
                  ),
                  SizedBox(width: metrics.gap),
                  Text(
                    mpLocator.appLocalizations.interfaceStyleActionFinish,
                    style: TextStyle(
                      color: scope.theme.onAccent,
                      fontSize: metrics.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The scrap drawn on, and the way to another.
class MPScrapPicker extends StatelessWidget {
  static const int _newScrap = -1;

  final TH2FileEditController controller;

  const MPScrapPicker({required this.controller, super.key});

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;

    return Observer(
      builder: (_) {
        controller.redrawTriggerAllElements;

        final int active = controller.activeScrapID;

        return PopupMenuButton<int>(
          tooltip: mpLocator.appLocalizations.interfaceStyleScrapInUse,
          initialValue: active,
          color: scope.theme.panel,
          onSelected: (int id) => (id == _newScrap)
              ? MPStyleCommands(controller).addScrap.onTap!()
              : controller.setActiveScrap(id),
          itemBuilder: (_) => <PopupMenuEntry<int>>[
            for (final MapEntry<int, String> scrap
                in controller.availableScraps().entries)
              PopupMenuItem<int>(
                value: scrap.key,
                child: Text(
                  scrap.value,
                  style: TextStyle(
                    color: scope.theme.onBar,
                    fontSize: metrics.text,
                    fontWeight: (scrap.key == active)
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            const PopupMenuDivider(),
            PopupMenuItem<int>(
              value: _newScrap,
              child: Text(
                mpLocator.appLocalizations.interfaceStyleActionNewScrap,
                style: TextStyle(
                  color: scope.theme.onBar,
                  fontSize: metrics.text,
                ),
              ),
            ),
          ],
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: metrics.button,
              maxWidth: 160 * metrics.scale,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: metrics.gap),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.layers_outlined,
                    size: 18 * metrics.scale,
                    color: scope.theme.onBar,
                  ),
                  SizedBox(width: 6 * metrics.scale),
                  Flexible(
                    child: Text(
                      controller.currentScrapName.isEmpty
                          ? mpLocator.appLocalizations.interfaceStyleScrapNone
                          : controller.currentScrapName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scope.theme.onBar,
                        fontSize: metrics.text,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down,
                    size: 18 * metrics.scale,
                    color: scope.theme.onBar,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Zoom out, how much, in, and everything. Two fingers and the wheel do it
/// too.
class MPZoomControls extends StatelessWidget {
  final TH2FileEditController controller;

  /// Only the button that fits the scrap, where fingers do the rest.
  final bool isShort;

  const MPZoomControls({
    required this.controller,
    this.isShort = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;

    return Observer(
      builder: (_) {
        final MPStyleCommands commands = MPStyleCommands(controller);

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!isShort) MPStyleButton(commands.zoomOut),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4 * metrics.scale),
              child: SizedBox(
                width: 52 * metrics.scale,
                child: Text(
                  controller.canvasScaleAsPercentageText,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: scope.theme.onBar,
                    fontSize: metrics.smallText,
                  ),
                ),
              ),
            ),
            if (!isShort) MPStyleButton(commands.zoomIn),
            MPStyleButton(commands.zoomToFit),
          ],
        );
      },
    );
  }
}

/// The user's few symbols, one touch away.
class MPFavoritesStrip extends StatelessWidget {
  final TH2FileEditController controller;
  final Axis axis;
  final MainAxisAlignment alignment;

  const MPFavoritesStrip({
    required this.controller,
    this.axis = Axis.horizontal,
    this.alignment = MainAxisAlignment.start,
    super.key,
  });

  /// The space the strip needs across.
  static double extentOf(BuildContext context) {
    final MPStyleMetrics metrics = MPStyleScope.of(context).metrics;

    return _pictureSize(metrics) +
        (MediaQuery.textScalerOf(context).scale(11 * metrics.scale) *
            1.12 *
            2) +
        (12 * metrics.scale);
  }

  static double _pictureSize(MPStyleMetrics metrics) =>
      (metrics.isTouch ? 36 : 30) * metrics.scale;

  @override
  Widget build(BuildContext context) {
    final MPStyleMetrics metrics = MPStyleScope.of(context).metrics;

    return Observer(
      builder: (_) {
        final MPPLATypeSubtype? inUse = MPSymbolCatalog.inUse(controller);
        final List<MPPLATypeSubtype> favorites = MPSymbolCatalog.favorites;

        return MPStyleStrip(
          axis: axis,
          alignment: alignment,
          children: <Widget>[
            /// One picked elsewhere shows in the place of the button for all
            /// of them, so that the favorites never move.
            if ((inUse != null) &&
                !favorites.contains(inUse) &&
                (controller.defaultOptionsController.savedSymbolInUse == null))
              _tile(
                metrics,
                inUse,
                onTap: () => showMPSymbolBrowser(context, controller),
              )
            else
              MPStyleButton(
                MPStyleCommand(
                  id: 'allSymbols',
                  label: mpLocator.appLocalizations.interfaceStyleSymbolsAll,
                  icon: Icons.apps,
                  onTap: () => showMPSymbolBrowser(context, controller),
                ),
                shape: MPStyleButtonShape.tool,
                width: 72 * metrics.scale,
              ),

            /// Those with their options first: the user chose each one.
            for (final MPSavedSymbol saved in MPSavedSymbols.all)
              _tile(metrics, saved.symbol, saved: saved),
            for (final MPPLATypeSubtype symbol in favorites)
              _tile(metrics, symbol),
          ],
        );
      },
    );
  }

  Widget _tile(
    MPStyleMetrics metrics,
    MPPLATypeSubtype symbol, {
    MPSavedSymbol? saved,
    VoidCallback? onTap,
  }) => MPSymbolTile(
    symbol: symbol,
    saved: saved,
    onTap: onTap,
    controller: controller,
    width: 72 * metrics.scale,
    pictureSize: _pictureSize(metrics),
  );
}
