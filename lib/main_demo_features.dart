// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_dialog_aux.dart';
import 'package:mapiah/src/controllers/mp_workspace_window_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_th2_file_edit_state_type.dart';

/// Something new to try in the demo. Only the demo shows these texts, so they
/// are in English alone.
class _Feature {
  /// What comes after the style in the address.
  final String id;
  final String title;
  final String text;

  /// The button to press first.
  final String? button;

  /// The file it is tried on.
  final String file;

  /// The scrap to draw on, of the cave's drawing.
  final String scrap;

  const _Feature({
    required this.id,
    required this.title,
    required this.text,
    this.button,
    this.file = 'rabbit.th2',
    this.scrap = 'ps1',
  });
}

/// The features of the demo, as a guide over the drawing.
class MPDemoFeatures {
  static const List<_Feature> _features = <_Feature>[
    _Feature(
      id: 'start',
      title: 'New things to try',
      text:
          'Each step here shows one new feature and how to try it. Go through '
          'them with Next, or pick one from the list below. The arrow above '
          'folds this card away.',
    ),
    _Feature(
      id: 'tidy',
      title: 'Tidy lines',
      text:
          'Tap Draw, then draw a shaky line with one finger. It turns smooth '
          'when you lift the finger. Tap As drawn or Straight below to see the '
          'same line that way.',
      button: 'draw',
    ),
    _Feature(
      id: 'saved',
      title: 'Saved symbols',
      text:
          'Tap Select, then a symbol of the cave. Change its Options if '
          'you like, then tap Save symbol. It becomes the first of your '
          'symbols, with its options.',
      button: 'select',
    ),
    _Feature(
      id: 'brush',
      title: 'Brush for blocks and pebbles',
      text:
          'Tap Point, then Brush at the bottom of the drawing. Drag a finger '
          'to scatter blocks. The buttons beside it change the width and how '
          'dense it is.',
      button: 'point',
    ),
    _Feature(
      id: 'walls',
      title: 'Suggested walls',
      text:
          'This passage has only survey stations. Tap View, at the top right, '
          'then Suggest walls. Dashed walls appear. Add walls keeps them. The '
          'passage and its measurements are made up.',
      button: 'view',
      file: 'passage/passage.th2',
    ),
    _Feature(
      id: 'measure',
      title: 'Measure',
      text:
          'Tap Measure, then drag across the drawing. The distance and the '
          'direction show at the top. Tap Select to stop.',
      button: 'measure',
    ),
    _Feature(
      id: 'totals',
      title: 'Scrap totals',
      text:
          'The floor area, wall length and stations of the scrap you draw '
          'now show. Draw or move a wall and watch them change. View has the '
          'switch.',
      button: 'view',
    ),
    _Feature(
      id: 'dark',
      title: 'Dark theme',
      text:
          'Tap View, at the top right, and turn on Dark theme. The windows and '
          'the drawing turn dark, and red walls stay red.',
      button: 'view',
    ),
    _Feature(
      id: 'compare',
      title: 'Compare two versions',
      text:
          'Tap View, then Compare with an earlier version near the end of the '
          'list, and pick rabbit-earlier.th2. The arrows at the bottom go from '
          'one change to the next.',
      button: 'view',
    ),
    _Feature(
      id: 'export',
      title: 'Export as a picture',
      text:
          'Tap View, then Export as picture near the end of the list. The '
          'finished picture shows at once. If Save does nothing here, hold a '
          'finger on the picture to save it.',
      button: 'view',
    ),
    _Feature(
      id: 'tutorial',
      title: 'First-run tutorial',
      text:
          'Tap View, at the top right, then Tutorial at the end of the list. '
          'It waits for you to do each thing in the drawing.',
      button: 'view',
    ),
    _Feature(
      id: 'neighbors',
      title: 'Neighboring scraps',
      text:
          'The other scraps of the cave now show faded around the one you '
          'draw, joined as on the map. View, at the top right, has the switch.',
      button: 'view',
      scrap: 'ps2',
    ),
    _Feature(
      id: 'warnings',
      title: 'Wall warnings',
      text:
          'Orange rings mark walls that cross or almost meet. Tap the warning '
          'sign over the drawing to go from one to the next.',
      file: 'walls-to-check.th2',
    ),
    _Feature(
      id: 'ids',
      title: 'Repeated IDs',
      text:
          'Mapiah used to refuse this drawing, as two of its walls have the '
          'same ID. Now it opens. Tap Fix in the banner to rename one.',
      file: 'repeated-ids.th2',
    ),
  ];

  static int indexOf(String id) {
    final int index = _features.indexWhere(
      (_Feature feature) => feature.id == id,
    );

    return (index < 0) ? 0 : index;
  }

  static MPGuide guide({required String Function(String name) pathOf}) =>
      MPGuide(
        title: 'New features',
        hasContents: true,
        isKept: true,
        steps: ({required bool isTouch}) => <MPGuideStep>[
          for (final _Feature feature in _features)
            MPGuideStep(
              title: feature.title,
              text: feature.text,
              highlight: (_) => feature.button,
              onStart: (TH2FileEditController controller) => _start(
                feature,
                path: pathOf(feature.file),
                controller: controller,
              ),
            ),
        ],
      );

  static void _start(
    _Feature feature, {
    required String path,
    required TH2FileEditController controller,
  }) {
    final MPWorkspaceWindowController window =
        mpLocator.mpGeneralController.mainWindow;

    if (window.activeFilename != path) {
      if (window.hasTab(path)) {
        window.setActiveFilename(path);
      } else {
        unawaited(MPDialogAux.openSystemFiles(<String>[path]));
      }

      return;
    }

    /// Without what the feature before left open.
    if (controller.suggestedWallsController.isShowing) {
      controller.suggestedWallsController.toggle();
    }
    controller.stateController.setState(
      MPTH2FileEditStateType.selectEmptySelection,
    );

    if (feature.file == 'rabbit.th2') {
      final int? scrapID = controller.th2File.mpIDByTHID(feature.scrap);

      if (scrapID != null) {
        controller.setActiveScrap(scrapID);
      }
    }

    /// Only there, as they would be in the way of the other features.
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_ShowNeighboringScraps,
      feature.id == 'neighbors',
    );
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_ShowWallWarnings,
      feature.id == 'warnings',
    );
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_ShowScrapTotals,
      feature.id == 'totals',
    );
  }
}
