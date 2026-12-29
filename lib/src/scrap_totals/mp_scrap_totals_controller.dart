// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/mp_settings_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals.dart';
import 'package:mobx/mobx.dart';

/// The totals of the active scrap of a drawing, while the setting is on.
class MPScrapTotalsController {
  static const MPSettingID settingID = MPSettingID.TH2Edit_ShowScrapTotals;

  final TH2FileEditController th2FileEditController;

  late final Computed<MPScrapTotals?> _totals = Computed<MPScrapTotals?>(
    _newTotals,
    name: 'MPScrapTotalsController.totals',
  );

  MPScrapTotalsController({required this.th2FileEditController});

  /// Whether the setting is on. Observable.
  static bool get isEnabled {
    final MPSettingsController settingsController =
        mpLocator.mpSettingsController;

    settingsController.getTrigger(settingID);

    return settingsController.getBoolWithDefault(settingID);
  }

  static void toggleSetting() {
    final MPSettingsController settingsController =
        mpLocator.mpSettingsController;

    settingsController.setBool(
      settingID,
      !settingsController.getBoolWithDefault(settingID),
    );
  }

  /// Worked out again only when the drawing or the active scrap changes. Null
  /// with the setting off or without a scrap. Observable.
  MPScrapTotals? get totals => _totals.value;

  MPScrapTotals? _newTotals() {
    if (!isEnabled || !th2FileEditController.isFileLoaded) {
      return null;
    }

    /// Read for MobX: every change of the drawing goes through a command.
    th2FileEditController.modelRevision;

    final THElement? scrap = th2FileEditController.th2File.tryElementByMPID(
      th2FileEditController.activeScrapID,
    );

    return (scrap is THScrap)
        ? MPScrapTotals.of(scrap, th2File: th2FileEditController.th2File)
        : null;
  }
}
