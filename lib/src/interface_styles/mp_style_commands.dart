// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_shortcut.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/controllers/types/mp_zoom_to_fit_type.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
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
    label: 'Select',
    icon: Icons.near_me_outlined,
    shortcut: MPShortcut.selectTool,
    isOn: controller.isSelectMode && !controller.isAddElementMode,
    onTap: controller.enableSelectButton
        ? () => _press(MPButtonType.select)
        : null,
  );

  MPStyleCommand get editPoints => MPStyleCommand(
    id: 'editPoints',
    label: 'Edit points',
    icon: Icons.polyline_outlined,
    shortcut: MPShortcut.editLine,
    isOn: controller.isEditLineMode,
    onTap: controller.enableNodeEditButton
        ? () => _press(MPButtonType.nodeEdit)
        : null,
  );

  MPStyleCommand get draw => _add(
    id: 'draw',
    label: 'Draw',
    icon: Icons.gesture,
    shortcut: MPShortcut.addFreehandLine,
    button: MPButtonType.addFreehandLine,
  );

  MPStyleCommand get line => _add(
    id: 'line',
    label: 'Line',
    icon: Icons.timeline,
    shortcut: MPShortcut.addLine,
    button: MPButtonType.addLine,
  );

  MPStyleCommand get point => _add(
    id: 'point',
    label: 'Point',
    icon: Icons.place_outlined,
    shortcut: MPShortcut.addPoint,
    button: MPButtonType.addPoint,
  );

  MPStyleCommand get area => _add(
    id: 'area',
    label: 'Area',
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
  ];

  MPStyleCommand get undo => MPStyleCommand(
    id: 'undo',
    label: 'Undo',
    icon: Icons.undo,
    shortcut: MPShortcut.undo,
    onTap: controller.hasUndo ? controller.requestUndo : null,
  );

  MPStyleCommand get redo => MPStyleCommand(
    id: 'redo',
    label: 'Redo',
    icon: Icons.redo,
    shortcut: MPShortcut.redo,
    onTap: controller.hasRedo ? controller.requestRedo : null,
  );

  MPStyleCommand get addScrap => MPStyleCommand(
    id: 'addScrap',
    label: 'New scrap',
    icon: Icons.note_add_outlined,
    shortcut: MPShortcut.addScrap,
    onTap: () => _press(MPButtonType.addScrap),
  );

  MPStyleCommand get addImage => MPStyleCommand(
    id: 'addImage',
    label: 'Add image',
    icon: Icons.add_photo_alternate_outlined,
    shortcut: MPShortcut.addImage,
    onTap: () => _press(MPButtonType.addImage),
  );

  MPStyleCommand get images => _command(
    id: 'images',
    label: 'Images',
    icon: Icons.image_outlined,
    shortcut: MPShortcut.changeImage,
  );

  MPStyleCommand get zoomIn => MPStyleCommand(
    id: 'zoomIn',
    label: 'Zoom in',
    icon: Icons.add,
    shortcut: MPShortcut.zoomIn,
    onTap: controller.zoomIn,
  );

  MPStyleCommand get zoomOut => MPStyleCommand(
    id: 'zoomOut',
    label: 'Zoom out',
    icon: Icons.remove,
    shortcut: MPShortcut.zoomOut,
    onTap: controller.zoomOut,
  );

  /// The scrap in use, or the file when it has only one.
  MPStyleCommand get zoomToFit => MPStyleCommand(
    id: 'zoomToFit',
    label: 'Fit scrap',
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
      label: 'Snap',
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
    label: 'Finished look',
    icon: Icons.auto_awesome_outlined,
    isOn: MPInterfaceStyles.isFinishedLook,
    onTap: () =>
        MPInterfaceStyles.isFinishedLook = !MPInterfaceStyles.isFinishedLook,
  );

  MPStyleCommand get loupe => MPStyleCommand(
    id: 'loupe',
    label: 'Magnifier',
    icon: Icons.zoom_in,
    shortcut: MPShortcut.toggleLoupe,
    isOn: MPInterfaceStyles.isLoupeOn,
    onTap: controller.toggleShowLoupeSetting,
  );

  MPStyleCommand get options => _command(
    id: 'options',
    label: 'Options',
    icon: Icons.tune,
    shortcut: MPShortcut.openOptions,
  );

  MPStyleCommand get duplicate => _command(
    id: 'duplicate',
    label: 'Duplicate',
    icon: Icons.copy_all_outlined,
    shortcut: MPShortcut.duplicate,
  );

  MPStyleCommand get delete => MPStyleCommand(
    id: 'delete',
    label: 'Delete',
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
    label: 'Flip side',
    icon: Icons.compare_arrows,
    shortcut: MPShortcut.toggleReverse,
  );

  MPStyleCommand get smooth => _command(
    id: 'smooth',
    label: 'Smooth',
    icon: Icons.blur_on,
    shortcut: MPShortcut.toggleSmooth,
  );

  MPStyleCommand get simplify => _command(
    id: 'simplify',
    label: 'Simplify',
    icon: Icons.auto_graph,
    shortcut: MPShortcut.simplifyLines,
  );

  MPStyleCommand get deselect => MPStyleCommand(
    id: 'deselect',
    label: 'Deselect',
    icon: Icons.deselect,
    shortcut: MPShortcut.close,
    onTap: hasSelection
        ? () => controller.stateController.state.onDeselectAll()
        : null,
  );

  bool get hasSelection =>
      controller.selectionController.mpSelectedElementsLogical.isNotEmpty;

  /// What applies to the selection, the most used first. Those that don't
  /// apply to it are left out.
  List<MPStyleCommand> get selectionActions => <MPStyleCommand>[
    options,
    delete,
    duplicate,
    if (controller.enableNodeEditButton && !controller.isEditLineMode)
      editPoints,
    _command(
      id: 'addLinePoints',
      label: 'Add points',
      icon: Icons.add_circle_outline,
      shortcut: MPShortcut.addLinePoints,
    ),
    reverse,
    smooth,
    simplify,
    _command(
      id: 'toggleClose',
      label: 'Close line',
      icon: Icons.pentagon_outlined,
      shortcut: MPShortcut.toggleClose,
    ),
    _command(
      id: 'convertToBezier',
      label: 'To curves',
      icon: Icons.show_chart,
      shortcut: MPShortcut.convertToBezier,
    ),
    _command(
      id: 'convertToStraight',
      label: 'To straight',
      icon: Icons.horizontal_rule,
      shortcut: MPShortcut.convertToStraight,
    ),
    _command(
      id: 'joinLines',
      label: 'Join lines',
      icon: Icons.merge,
      shortcut: MPShortcut.joinLines,
    ),
    _command(
      id: 'splitLinesAtCrossings',
      label: 'Split at crossings',
      icon: Icons.call_split,
      shortcut: MPShortcut.splitLinesAtCrossings,
    ),
    _command(
      id: 'splitLineAtPoints',
      label: 'Split here',
      icon: Icons.content_cut,
      shortcut: MPShortcut.splitLineAtPoints,
    ),
    _command(
      id: 'mergeAreas',
      label: 'Merge areas',
      icon: Icons.join_inner,
      shortcut: MPShortcut.mergeAreas,
    ),
    _command(
      id: 'mirrorHorizontally',
      label: 'Mirror left-right',
      icon: Icons.flip,
      shortcut: MPShortcut.mirrorHorizontally,
    ),
    _command(
      id: 'mirrorVertically',
      label: 'Mirror up-down',
      icon: Icons.flip_camera_android,
      shortcut: MPShortcut.mirrorVertically,
    ),
    _command(
      id: 'bringForward',
      label: 'Forward',
      icon: Icons.flip_to_front,
      shortcut: MPShortcut.bringForward,
    ),
    _command(
      id: 'sendBackward',
      label: 'Backward',
      icon: Icons.flip_to_back,
      shortcut: MPShortcut.sendBackward,
    ),
    _command(
      id: 'toggleHidden',
      label: 'Hide',
      icon: Icons.visibility_off_outlined,
      shortcut: MPShortcut.toggleHidden,
    ),
    deselect,
  ].where((MPStyleCommand command) => command.isEnabled).toList();

  /// Everything the search finds by name.
  List<MPStyleCommand> get all => <MPStyleCommand>[
    ...tools,
    undo,
    redo,
    addScrap,
    addImage,
    images,
    zoomToFit,
    MPStyleCommand(
      id: 'zoomToFile',
      label: 'Fit whole file',
      icon: Icons.zoom_out_map,
      shortcut: MPShortcut.zoomToFile,
      onTap: () => controller.zoomToFit(zoomFitToType: MPZoomToFitType.file),
    ),
    zoomIn,
    zoomOut,
    snap,
    finishedLook,
    loupe,
    _command(
      id: 'selectAll',
      label: 'Select all',
      icon: Icons.select_all,
      shortcut: MPShortcut.selectAll,
    ),
    _command(
      id: 'copy',
      label: 'Copy',
      icon: Icons.content_copy,
      shortcut: MPShortcut.copy,
    ),
    _command(
      id: 'cut',
      label: 'Cut',
      icon: Icons.content_cut,
      shortcut: MPShortcut.cut,
    ),
    _command(
      id: 'paste',
      label: 'Paste',
      icon: Icons.content_paste,
      shortcut: MPShortcut.paste,
    ),
    MPStyleCommand(
      id: 'textMode',
      label: 'Edit as text',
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
