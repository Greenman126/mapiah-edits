// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_dialog_aux.dart';
import 'package:mapiah/src/controllers/mp_workspace_window_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/interface_styles/mp_guide.dart';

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

  /// Prepares the drawing for it.
  final void Function(TH2FileEditController controller)? prepare;

  const _Feature({
    required this.id,
    required this.title,
    required this.text,
    this.button,
    this.file = 'rabbit.th2',
    this.prepare,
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

    /// Only there, as they would be in the way of the other features.
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_ShowNeighboringScraps,
      feature.id == 'neighbors',
    );
    feature.prepare?.call(controller);
  }
}
