// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/quick_drawing/mp_quick_drawing_bar.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:material_ui/material_ui.dart';

/// What is done to a freehand line when it is finished.
enum MPLineFinish {
  /// Straight line segments that follow the hand.
  asDrawn,

  /// Curves without the tremor of the hand.
  smooth,

  /// Straight lines from corner to corner.
  straight;

  /// The one in use, also in the next sessions. Read it inside an
  /// `Observer`.
  static MPLineFinish get current {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.Internal_FreehandLineFinish,
    );

    return values.asNameMap()[mpLocator.mpSettingsController
            .getStringWithDefault(MPSettingID.Internal_FreehandLineFinish)] ??
        asDrawn;
  }

  static set current(MPLineFinish value) => mpLocator.mpSettingsController
      .setString(MPSettingID.Internal_FreehandLineFinish, value.name);

  IconData get icon => switch (this) {
    asDrawn => Icons.gesture,
    smooth => Icons.auto_fix_high,
    straight => Icons.horizontal_rule,
  };

  String get label {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return switch (this) {
      asDrawn => texts.quickDrawingFinishAsDrawn,
      smooth => texts.quickDrawingFinishSmooth,
      straight => texts.quickDrawingFinishStraight,
    };
  }

  String get tooltip {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return switch (this) {
      asDrawn => texts.quickDrawingFinishAsDrawnTooltip,
      smooth => texts.quickDrawingFinishSmoothTooltip,
      straight => texts.quickDrawingFinishStraightTooltip,
    };
  }
}

/// While the freehand tool is in use, the choice of [MPLineFinish].
class MPLineFinishBar extends StatelessWidget {
  final TH2FileEditController controller;

  /// See [MPQuickDrawingBar.isInColumn].
  final bool isInColumn;

  const MPLineFinishBar({
    required this.controller,
    this.isInColumn = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Observer(
    builder: (_) {
      if (!controller.isAddElementMode ||
          (controller.activeAddElementButton != MPButtonType.addFreehandLine)) {
        return const SizedBox.shrink();
      }

      final MPLineFinish current = MPLineFinish.current;

      return MPQuickDrawingBar(
        isInColumn: isInColumn,
        children: <Widget>[
          for (final MPLineFinish finish in MPLineFinish.values)
            MPQuickDrawingChoice(
              key: ValueKey<String>('MPLineFinish|${finish.name}'),
              controller: controller,
              icon: finish.icon,
              label: finish.label,
              tooltip: finish.tooltip,
              isOn: finish == current,
              onTap: () =>
                  controller.freehandLineCreationController.finishAs(finish),
            ),
        ],
      );
    },
  );
}
