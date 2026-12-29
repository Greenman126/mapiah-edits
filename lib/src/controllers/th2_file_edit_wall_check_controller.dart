// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_wall_check_aux.dart';
import 'package:mapiah/src/controllers/mp_settings_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mobx/mobx.dart';

/// The warnings about the walls of the active scrap: see [MPWallCheckAux].
class TH2FileEditWallCheckController {
  final TH2FileEditController _th2FileEditController;

  TH2FileEditWallCheckController(this._th2FileEditController);

  /// The problem [showNextProblem] went to last.
  MPWallProblem? _shownProblem;

  late final Computed<MPWallCheck> _wallCheck = Computed<MPWallCheck>(
    _checkWalls,
    name: 'TH2FileEditWallCheckController.wallCheck',
  );

  /// Worked out again only when the drawing, the active scrap or the setting
  /// changes. Empty with the setting off.
  MPWallCheck get wallCheck => _wallCheck.value;

  MPWallCheck _checkWalls() {
    final MPSettingsController settingsController =
        mpLocator.mpSettingsController;

    settingsController.getTrigger(MPSettingID.TH2Edit_ShowWallWarnings);

    if (!_th2FileEditController.isFileLoaded ||
        !settingsController.getBoolWithDefault(
          MPSettingID.TH2Edit_ShowWallWarnings,
        )) {
      return MPWallCheck.empty;
    }

    /// Read for MobX: every change of the drawing goes through a command.
    _th2FileEditController.modelRevision;

    final THElement? scrap = _th2FileEditController.th2File.tryElementByMPID(
      _th2FileEditController.activeScrapID,
    );

    return (scrap is THScrap)
        ? MPWallCheckAux.check(
            scrap,
            th2File: _th2FileEditController.th2File,
            isLineInProgress:
                _th2FileEditController.showAddLine ||
                _th2FileEditController.showAddFreehandLine,
          )
        : MPWallCheck.empty;
  }

  /// Centers the canvas on the next problem, the first one after the last, and
  /// says in the status bar what it is.
  void showNextProblem() {
    final List<MPWallProblem> problems = wallCheck.problems;

    if (problems.isEmpty) {
      return;
    }

    final MPWallProblem? shownProblem = _shownProblem;
    final int index = (shownProblem == null)
        ? 0
        : (problems.indexOf(shownProblem) + 1) % problems.length;
    final MPWallProblem problem = problems[index];
    final AppLocalizations appLocalizations = mpLocator.appLocalizations;

    _shownProblem = problem;
    _th2FileEditController.centerCanvasOn(problem.position);
    _th2FileEditController.setStatusBarMessage(
      appLocalizations.th2FileEditPageWallWarningPosition(
        index + 1,
        problems.length,
        switch (problem.kind) {
          MPWallProblemKind.closingLineCrossing =>
            appLocalizations.th2FileEditPageWallWarningClosingLineCrossing,
          MPWallProblemKind.crossing =>
            appLocalizations.th2FileEditPageWallWarningCrossing,
          MPWallProblemKind.gap =>
            appLocalizations.th2FileEditPageWallWarningGap,
        },
      ),
    );
  }

  void toggleSetting() {
    final MPSettingsController settingsController =
        mpLocator.mpSettingsController;

    settingsController.setBool(
      MPSettingID.TH2Edit_ShowWallWarnings,
      !settingsController.getBoolWithDefault(
        MPSettingID.TH2Edit_ShowWallWarnings,
      ),
    );
  }
}
