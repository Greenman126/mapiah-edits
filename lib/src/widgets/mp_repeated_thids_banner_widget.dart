// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/th2_edit_mode.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/widgets/mp_repeated_thids_dialog_widget.dart';
import 'package:material_ui/material_ui.dart';

/// Over the drawing, while it repeats IDs: how many, and the button that opens
/// the dialog that fixes them. Hiding it lasts until the file's tab is opened
/// again.
class MPRepeatedTHIDsBannerWidget extends StatefulWidget {
  final TH2FileEditController th2FileEditController;

  const MPRepeatedTHIDsBannerWidget({
    super.key,
    required this.th2FileEditController,
  });

  @override
  State<MPRepeatedTHIDsBannerWidget> createState() =>
      _MPRepeatedTHIDsBannerWidgetState();
}

class _MPRepeatedTHIDsBannerWidgetState
    extends State<MPRepeatedTHIDsBannerWidget> {
  bool _isHidden = false;

  @override
  Widget build(BuildContext context) {
    final TH2FileEditController controller = widget.th2FileEditController;
    final AppLocalizations appLocalizations = MPLocator().appLocalizations;

    return Observer(
      builder: (BuildContext context) {
        // Read for MobX: the IDs follow the model, which every command
        // changes and a load or a return from text mode replaces.
        controller.structureRevision;
        controller.modelRevision;

        if (_isHidden ||
            !controller.isFileLoaded ||
            controller.isBroken ||
            (controller.editMode != TH2EditMode.canvas)) {
          return const SizedBox.shrink();
        }

        final int count = controller.th2File.repeatedTHIDs.length;

        if (count == 0) {
          return const SizedBox.shrink();
        }

        return MaterialBanner(
          key: const ValueKey<String>('MPRepeatedTHIDsBanner'),
          leading: const Icon(Icons.warning_amber_outlined),
          content: Text(appLocalizations.repeatedIDsBanner(count)),
          actions: <Widget>[
            TextButton(
              key: const ValueKey<String>('MPRepeatedTHIDsBannerHide'),
              onPressed: () => setState(() => _isHidden = true),
              child: Text(appLocalizations.repeatedIDsHideButton),
            ),
            TextButton(
              key: const ValueKey<String>('MPRepeatedTHIDsBannerFix'),
              onPressed: () => unawaited(
                MPRepeatedTHIDsDialogWidget.show(
                  context,
                  th2FileEditController: controller,
                ),
              ),
              child: Text(appLocalizations.repeatedIDsFixButton),
            ),
          ],
        );
      },
    );
  }
}
