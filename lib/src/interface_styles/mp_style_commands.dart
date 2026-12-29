// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_shortcut.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/controllers/types/mp_zoom_to_fit_type.dart';
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/drawing_comparison/mp_comparison_picker.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_controller.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals_controller.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols_dialog.dart';
import 'package:mapiah/src/picture_export/mp_picture_export_dialog.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobx/mobx.dart';

/// Something a button, a sector of the radial menu or a line of the search
/// does. The three styles show the same ones in different ways.
@immutable
class MPStyleCommand {
  final String id;

  /// One or two words: it is always shown, unlike a tooltip.
  final String label;
  final IconData icon;

  /// Shown in the tooltip and in the search.
  final MPShortcut? shortcut;
  final bool isOn;

  /// Null while there is nothing to act on.
  final VoidCallback? onTap;

  const MPStyleCommand({
    required this.id,
    required this.label,
    required this.icon,
    this.shortcut,
    this.isOn = false,
    this.onTap,
  });

  bool get isEnabled => onTap != null;

  String get tooltip => shortcut?.tooltip(label) ?? label;
}

/// The commands of a drawing. Read them inside an `Observer`.
class MPStyleCommands {
  final TH2FileEditController controller;

  const MPStyleCommands(this.controller);

  /// Whether lines are drawn by dragging, as with a pencil, or point by
  /// point. The last line tool used decides which one a new line symbol
  /// gets.
  static final Observable<bool> _isFreehand = Observable<bool>(true);

  static bool get isFreehand => _isFreehand.value;

  static set isFreehand(bool value) =>
      runInAction(() => _isFreehand.value = value);

  MPStyleCommand get select => MPStyleCommand(
    id: 'select',
    label: mpLocator.appLocalizations.interfaceStyleToolSelect,
    icon: Icons.near_me_outlined,
    shortcut: MPShortcut.selectTool,
    isOn: controller.isSelectMode && !controller.isAddElementMode,
    onTap: controller.enableSelectButton
        ? () => _press(MPButtonType.select)
        : null,
  );

  MPStyleCommand get editPoints => MPStyleCommand(
    id: 'editPoints',
    label: mpLocator.appLocalizations.interfaceStyleToolEditPoints,
    icon: Icons.polyline_outlined,
    shortcut: MPShortcut.editLine,
    isOn: controller.isEditLineMode,
    onTap: controller.enableNodeEditButton
        ? () => _press(MPButtonType.nodeEdit)
        : null,
  );

  MPStyleCommand get draw => _add(
    id: 'draw',
    label: mpLocator.appLocalizations.interfaceStyleToolDraw,
    icon: Icons.gesture,
    shortcut: MPShortcut.addFreehandLine,
    button: MPButtonType.addFreehandLine,
  );

  MPStyleCommand get line => _add(
    id: 'line',
    label: mpLocator.appLocalizations.interfaceStyleToolLine,
    icon: Icons.timeline,
    shortcut: MPShortcut.addLine,
    button: MPButtonType.addLine,
  );

  MPStyleCommand get point => _add(
    id: 'point',
    label: mpLocator.appLocalizations.interfaceStyleToolPoint,
    icon: Icons.place_outlined,
    shortcut: MPShortcut.addPoint,
    button: MPButtonType.addPoint,
  );

  MPStyleCommand get area => _add(
    id: 'area',
    label: mpLocator.appLocalizations.interfaceStyleToolArea,
    icon: Icons.format_shapes_outlined,
    shortcut: MPShortcut.addArea,
    button: MPButtonType.addArea,
  );

  /// In the order of a drawing session: look, draw, correct.
  List<MPStyleCommand> get tools => <MPStyleCommand>[
    select,
    draw,
    line,
    point,
    area,
    editPoints,
    measure,
  ];

  MPStyleCommand get measure => MPStyleCommand(
    id: 'measure',
    label: mpLocator.appLocalizations.mpMeasureTool,
    icon: Icons.straighten,
    shortcut: MPShortcut.measure,
    isOn: controller.isMeasuring,
    onTap: controller.toggleMeasuring,
  );

  MPStyleCommand get undo => MPStyleCommand(
    id: 'undo',
    label: mpLocator.appLocalizations.interfaceStyleActionUndo,
    icon: Icons.undo,
    shortcut: MPShortcut.undo,
    onTap: controller.hasUndo ? controller.requestUndo : null,
  );

  MPStyleCommand get redo => MPStyleCommand(
    id: 'redo',
    label: mpLocator.appLocalizations.interfaceStyleActionRedo,
    icon: Icons.redo,
    shortcut: MPShortcut.redo,
    onTap: controller.hasRedo ? controller.requestRedo : null,
  );

  MPStyleCommand get addScrap => MPStyleCommand(
    id: 'addScrap',
    label: mpLocator.appLocalizations.interfaceStyleActionNewScrap,
    icon: Icons.note_add_outlined,
    shortcut: MPShortcut.addScrap,
    onTap: () => _press(MPButtonType.addScrap),
  );

  MPStyleCommand get addImage => MPStyleCommand(
    id: 'addImage',
    label: mpLocator.appLocalizations.interfaceStyleActionAddImage,
    icon: Icons.add_photo_alternate_outlined,
    shortcut: MPShortcut.addImage,
    onTap: () => _press(MPButtonType.addImage),
  );

  MPStyleCommand get images => _command(
    id: 'images',
    label: mpLocator.appLocalizations.interfaceStyleActionImages,
    icon: Icons.image_outlined,
    shortcut: MPShortcut.changeImage,
  );

  MPStyleCommand get zoomIn => MPStyleCommand(
    id: 'zoomIn',
    label: mpLocator.appLocalizations.interfaceStyleActionZoomIn,
    icon: Icons.add,
    shortcut: MPShortcut.zoomIn,
    onTap: controller.zoomIn,
  );

  MPStyleCommand get zoomOut => MPStyleCommand(
    id: 'zoomOut',
    label: mpLocator.appLocalizations.interfaceStyleActionZoomOut,
    icon: Icons.remove,
    shortcut: MPShortcut.zoomOut,
    onTap: controller.zoomOut,
  );

  /// The scrap in use, or the file when it has only one.
  MPStyleCommand get zoomToFit => MPStyleCommand(
    id: 'zoomToFit',
    label: mpLocator.appLocalizations.interfaceStyleActionFitScrap,
    icon: Icons.fit_screen_outlined,
    shortcut: MPShortcut.zoomToScrap,
    onTap: () => controller.zoomToFit(
      zoomFitToType: controller.hasMultipleScraps
          ? MPZoomToFitType.scrap
          : MPZoomToFitType.file,
    ),
  );

  MPStyleCommand get snap {
    mpLocator.mpSettingsController.getTrigger(MPSettingID.TH2Edit_EnableSnap);

    return MPStyleCommand(
      id: 'snap',
      label: mpLocator.appLocalizations.interfaceStyleActionSnap,
      icon: Icons.attractions_outlined,
      shortcut: MPShortcut.toggleSnap,
      isOn: mpLocator.mpSettingsController.getBoolWithDefault(
        MPSettingID.TH2Edit_EnableSnap,
      ),
      onTap: controller.toggleEnableSnapSetting,
    );
  }

  MPStyleCommand get finishedLook => MPStyleCommand(
    id: 'finishedLook',
    label: mpLocator.appLocalizations.interfaceStyleActionFinishedLook,
    icon: Icons.auto_awesome_outlined,
    isOn: MPInterfaceStyles.isFinishedLook,
    onTap: () =>
        MPInterfaceStyles.isFinishedLook = !MPInterfaceStyles.isFinishedLook,
  );

  MPStyleCommand get exportPicture => MPStyleCommand(
    id: 'exportPicture',
    label: mpLocator.appLocalizations.mpExportPictureMenu,
    icon: Icons.ios_share,
    onTap: () => _inWindow(
      (BuildContext context) => showMPPictureExport(context, controller),
    ),
  );

  MPStyleCommand get compare => MPStyleCommand(
    id: 'compare',
    label: mpLocator.appLocalizations.mpCompareMenu,
    icon: Icons.compare_outlined,
    onTap: () => _inWindow(
      (BuildContext context) => showMPComparison(context, controller),
    ),
  );

  /// Opens a dialog, after the search or the sheet with this command closed.
  static void _inWindow(Future<void> Function(BuildContext context) show) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final BuildContext? context = mpLocator
          .mpGeneralController
          .activeWindow
          .navigatorKey
          .currentContext;

      if (context != null) {
        unawaited(show(context));
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  MPStyleCommand get darkTheme {
    final bool isOn = MPDarkTheme.isChosen;

    return MPStyleCommand(
      id: 'darkTheme',
      label: mpLocator.appLocalizations.mpDarkTheme,
      icon: Icons.dark_mode_outlined,
      isOn: isOn,
      onTap: () =>
          MPDarkTheme.choice = isOn ? MPAppTheme.light : MPAppTheme.dark,
    );
  }

  /// Whether what crosses the walls is cut off, as in Therion's map.
  MPStyleCommand get clip {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.TH2Edit_ClipAtScrapBorder,
    );

    return MPStyleCommand(
      id: 'clip',
      label: mpLocator.appLocalizations.interfaceStyleActionClip,
      icon: Icons.crop,
      shortcut: MPShortcut.toggleClipAtScrapBorder,
      isOn: mpLocator.mpSettingsController.getBoolWithDefault(
        MPSettingID.TH2Edit_ClipAtScrapBorder,
      ),
      onTap: controller.toggleClipAtScrapBorderSetting,
    );
  }

  /// Whether crossing and unclosed walls are marked.
  MPStyleCommand get wallWarnings {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.TH2Edit_ShowWallWarnings,
    );

    return MPStyleCommand(
      id: 'wallWarnings',
      label:
          mpLocator.appLocalizations.mpSettingsSettingTH2EditShowWallWarnings,
      icon: Icons.warning_amber_rounded,
      shortcut: MPShortcut.toggleWallWarnings,
      isOn: mpLocator.mpSettingsController.getBoolWithDefault(
        MPSettingID.TH2Edit_ShowWallWarnings,
      ),
      onTap: controller.wallCheckController.toggleSetting,
    );
  }

  /// Whether the scraps around the active one show, joined to it.
  MPStyleCommand get neighboringScraps => MPStyleCommand(
    id: 'neighboringScraps',
    label: mpLocator
        .appLocalizations
        .mpSettingsSettingTH2EditShowNeighboringScraps,
    icon: Icons.extension_outlined,
    shortcut: MPShortcut.toggleNeighboringScraps,
    isOn: MPNeighboringScrapsController.isEnabled,
    onTap: MPNeighboringScrapsController.toggleSetting,
  );

  /// Whether the area, the wall length and so on of the active scrap show.
  MPStyleCommand get scrapTotals => MPStyleCommand(
    id: 'scrapTotals',
    label: mpLocator.appLocalizations.mpSettingsSettingTH2EditShowScrapTotals,
    icon: Icons.functions,
    shortcut: MPShortcut.toggleScrapTotals,
    isOn: MPScrapTotalsController.isEnabled,
    onTap: MPScrapTotalsController.toggleSetting,
  );

  /// Walls drawn from what the survey measured, to add or not.
  MPStyleCommand get suggestWalls => MPStyleCommand(
    id: 'suggestWalls',
    label: mpLocator.appLocalizations.mpSuggestWalls,
    icon: Icons.auto_fix_high,
    shortcut: MPShortcut.suggestWalls,
    isOn: controller.suggestedWallsController.isShowing,
    onTap: controller.suggestedWallsController.toggle,
  );

  MPStyleCommand get loupe => MPStyleCommand(
    id: 'loupe',
    label: mpLocator.appLocalizations.interfaceStyleActionMagnifier,
    icon: Icons.zoom_in,
    shortcut: MPShortcut.toggleLoupe,
    isOn: MPInterfaceStyles.isLoupeOn,
    onTap: controller.toggleShowLoupeSetting,
  );

  MPStyleCommand get options => _command(
    id: 'options',
    label: mpLocator.appLocalizations.interfaceStyleActionOptions,
    icon: Icons.tune,
    shortcut: MPShortcut.openOptions,
  );

  MPStyleCommand get duplicate => _command(
    id: 'duplicate',
    label: mpLocator.appLocalizations.interfaceStyleActionDuplicate,
    icon: Icons.copy_all_outlined,
    shortcut: MPShortcut.duplicate,
  );

  MPStyleCommand get delete => MPStyleCommand(
    id: 'delete',
    label: mpLocator.appLocalizations.interfaceStyleActionDelete,
    icon: Icons.delete_outline,
    shortcut: MPShortcut.remove,
    onTap: controller.enableRemoveButton
        ? () {
            controller.overlayWindowController.clearOverlayWindows();
            _press(MPButtonType.remove);
          }
        : null,
  );

  MPStyleCommand get reverse => _command(
    id: 'reverse',
    label: mpLocator.appLocalizations.interfaceStyleActionFlipSide,
    icon: Icons.compare_arrows,
    shortcut: MPShortcut.toggleReverse,
  );

  MPStyleCommand get smooth => _command(
    id: 'smooth',
    label: mpLocator.appLocalizations.interfaceStyleActionSmooth,
    icon: Icons.blur_on,
    shortcut: MPShortcut.toggleSmooth,
  );

  MPStyleCommand get simplify => _command(
    id: 'simplify',
    label: mpLocator.appLocalizations.interfaceStyleActionSimplify,
    icon: Icons.auto_graph,
    shortcut: MPShortcut.simplifyLines,
  );

  MPStyleCommand get deselect => MPStyleCommand(
    id: 'deselect',
    label: mpLocator.appLocalizations.interfaceStyleActionDeselect,
    icon: Icons.deselect,
    shortcut: MPShortcut.close,
    onTap: hasSelection
        ? () => controller.stateController.state.onDeselectAll()
        : null,
  );

  /// Keeps the selected symbol with its options, to draw more like it.
  MPStyleCommand get saveSymbol {
    final BuildContext? context = _context;

    return MPStyleCommand(
      id: 'saveSymbol',
      label: mpLocator.appLocalizations.quickDrawingSavedSymbolSave,
      icon: Icons.bookmark_add_outlined,
      onTap:
          ((context == null) ||
              (MPSavedSymbols.ofSelection(controller) == null))
          ? null
          : () => saveSelectedMPSymbol(context, controller),
    );
  }

  MPStyleCommand get savedSymbols {
    final BuildContext? context = _context;

    return MPStyleCommand(
      id: 'savedSymbols',
      label: mpLocator.appLocalizations.quickDrawingSavedSymbols,
      icon: Icons.bookmarks_outlined,
      isOn: controller.defaultOptionsController.savedSymbolInUse != null,
      onTap: (context == null)
          ? null
          : () => showMPSavedSymbols(context, controller),
    );
  }

  /// The brush that scatters the symbol of the point tool, or blocks when
  /// that one doesn't come in numbers.
  MPStyleCommand get brush => MPStyleCommand(
    id: 'brush',
    label: mpLocator.appLocalizations.quickDrawingBrush,
    icon: Icons.brush_outlined,
    isOn: controller.scatterBrush.isInUse,
    onTap: () {
      if (!controller.scatterBrush.isPointToolInUse) {
        _press(MPButtonType.addPoint);
      }
      controller.scatterBrush.toggle();
    },
  );

  /// What is done to the lines drawn by hand when they are finished.
  List<MPStyleCommand> get lineFinishes => <MPStyleCommand>[
    for (final MPLineFinish finish in MPLineFinish.values)
      MPStyleCommand(
        id: 'lineFinish${finish.name}',
        label: mpLocator.appLocalizations.quickDrawingFinishLabel(finish.label),
        icon: finish.icon,
        isOn: finish == MPLineFinish.current,
        onTap: () => controller.freehandLineCreationController.finishAs(finish),
      ),
  ];

  BuildContext? get _context => controller.th2FileFocusNode.context;

  bool get hasSelection =>
      controller.selectionController.mpSelectedElementsLogical.isNotEmpty;

  /// What applies to the selection, the most used first. Those that don't
  /// apply to it are left out.
  List<MPStyleCommand> get selectionActions => <MPStyleCommand>[
    options,
    delete,
    duplicate,
    saveSymbol,
    if (controller.enableNodeEditButton && !controller.isEditLineMode)
      editPoints,
    _command(
      id: 'addLinePoints',
      label: mpLocator.appLocalizations.interfaceStyleActionAddPoints,
      icon: Icons.add_circle_outline,
      shortcut: MPShortcut.addLinePoints,
    ),
    reverse,
    smooth,
    simplify,
    _command(
      id: 'toggleClose',
      label: mpLocator.appLocalizations.interfaceStyleActionCloseLine,
      icon: Icons.pentagon_outlined,
      shortcut: MPShortcut.toggleClose,
    ),
    _command(
      id: 'convertToBezier',
      label: mpLocator.appLocalizations.interfaceStyleActionToCurves,
      icon: Icons.show_chart,
      shortcut: MPShortcut.convertToBezier,
    ),
    _command(
      id: 'convertToStraight',
      label: mpLocator.appLocalizations.interfaceStyleActionToStraight,
      icon: Icons.horizontal_rule,
      shortcut: MPShortcut.convertToStraight,
    ),
    _command(
      id: 'joinLines',
      label: mpLocator.appLocalizations.interfaceStyleActionJoinLines,
      icon: Icons.merge,
      shortcut: MPShortcut.joinLines,
    ),
    _command(
      id: 'splitLinesAtCrossings',
      label: mpLocator.appLocalizations.interfaceStyleActionSplitAtCrossings,
      icon: Icons.call_split,
      shortcut: MPShortcut.splitLinesAtCrossings,
    ),
    _command(
      id: 'splitLineAtPoints',
      label: mpLocator.appLocalizations.interfaceStyleActionSplitHere,
      icon: Icons.content_cut,
      shortcut: MPShortcut.splitLineAtPoints,
    ),
    _command(
      id: 'mergeAreas',
      label: mpLocator.appLocalizations.interfaceStyleActionMergeAreas,
      icon: Icons.join_inner,
      shortcut: MPShortcut.mergeAreas,
    ),
    _command(
      id: 'mirrorHorizontally',
      label: mpLocator.appLocalizations.interfaceStyleActionMirrorLeftRight,
      icon: Icons.flip,
      shortcut: MPShortcut.mirrorHorizontally,
    ),
    _command(
      id: 'mirrorVertically',
      label: mpLocator.appLocalizations.interfaceStyleActionMirrorUpDown,
      icon: Icons.flip_camera_android,
      shortcut: MPShortcut.mirrorVertically,
    ),
    _command(
      id: 'bringForward',
      label: mpLocator.appLocalizations.interfaceStyleActionForward,
      icon: Icons.flip_to_front,
      shortcut: MPShortcut.bringForward,
    ),
    _command(
      id: 'sendBackward',
      label: mpLocator.appLocalizations.interfaceStyleActionBackward,
      icon: Icons.flip_to_back,
      shortcut: MPShortcut.sendBackward,
    ),
    _command(
      id: 'toggleHidden',
      label: mpLocator.appLocalizations.interfaceStyleActionHide,
      icon: Icons.visibility_off_outlined,
      shortcut: MPShortcut.toggleHidden,
    ),
    deselect,
  ].where((MPStyleCommand command) => command.isEnabled).toList();

  /// Everything the search finds by name.
  List<MPStyleCommand> get all => <MPStyleCommand>[
    ...tools,
    brush,
    savedSymbols,
    ...lineFinishes,
    undo,
    redo,
    addScrap,
    addImage,
    images,
    zoomToFit,
    MPStyleCommand(
      id: 'zoomToFile',
      label: mpLocator.appLocalizations.interfaceStyleActionFitFile,
      icon: Icons.zoom_out_map,
      shortcut: MPShortcut.zoomToFile,
      onTap: () => controller.zoomToFit(zoomFitToType: MPZoomToFitType.file),
    ),
    zoomIn,
    zoomOut,
    snap,
    finishedLook,
    clip,
    wallWarnings,
    neighboringScraps,
    scrapTotals,
    darkTheme,
    exportPicture,
    suggestWalls,
    compare,
    loupe,
    _command(
      id: 'selectAll',
      label: mpLocator.appLocalizations.interfaceStyleActionSelectAll,
      icon: Icons.select_all,
      shortcut: MPShortcut.selectAll,
    ),
    _command(
      id: 'copy',
      label: mpLocator.appLocalizations.interfaceStyleActionCopy,
      icon: Icons.content_copy,
      shortcut: MPShortcut.copy,
    ),
    _command(
      id: 'cut',
      label: mpLocator.appLocalizations.interfaceStyleActionCut,
      icon: Icons.content_cut,
      shortcut: MPShortcut.cut,
    ),
    _command(
      id: 'paste',
      label: mpLocator.appLocalizations.interfaceStyleActionPaste,
      icon: Icons.content_paste,
      shortcut: MPShortcut.paste,
    ),
    MPStyleCommand(
      id: 'textMode',
      label: mpLocator.appLocalizations.interfaceStyleActionEditAsText,
      icon: Icons.notes,
      shortcut: MPShortcut.toggleTextMode,
      onTap: controller.requestEnterTextMode,
    ),
    if (hasSelection)
      ...selectionActions.where(
        (MPStyleCommand command) => command.id != 'editPoints',
      ),
  ];

  bool get isDrawingLine =>
      controller.areaLineCreationController.newLine != null;

  /// Ends the line being drawn point by point. Without a keyboard there was
  /// no way to do it but to change tools.
  void finishLine() {
    if (controller.activeAddElementButton == MPButtonType.addArea) {
      controller.areaLineCreationController.finalizeNewAreaCreation();
    } else {
      controller.areaLineCreationController.finalizeNewLineCreation();
    }
    controller.triggerNewLineRedraw();
  }

  MPStyleCommand _add({
    required String id,
    required String label,
    required IconData icon,
    required MPShortcut shortcut,
    required MPButtonType button,
  }) => MPStyleCommand(
    id: id,
    label: label,
    icon: icon,
    shortcut: shortcut,
    isOn: controller.activeAddElementButton == button,
    onTap: () {
      if (button == MPButtonType.addFreehandLine) {
        isFreehand = true;
      } else if (button == MPButtonType.addLine) {
        isFreehand = false;
      }
      _press(button);
    },
  );

  MPStyleCommand _command({
    required String id,
    required String label,
    required IconData icon,
    required MPShortcut shortcut,
  }) => MPStyleCommand(
    id: id,
    label: label,
    icon: icon,
    shortcut: shortcut,
    onTap: controller.stateController.canPerformCommand(shortcut)
        ? () => controller.stateController.performCommand(shortcut)
        : null,
  );

  void _press(MPButtonType button) =>
      controller.stateController.onButtonPressed(button);
}
