// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:material_ui/material_ui.dart';

/// How many wall warnings the active scrap has. A click goes to the next one.
/// Nothing at all while there are none.
class MPWallWarningsButtonWidget extends StatelessWidget {
  final TH2FileEditController th2FileEditController;
  final TextStyle textStyle;

  const MPWallWarningsButtonWidget({
    super.key,
    required this.th2FileEditController,
    required this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Observer(
      builder: (_) {
        final int count =
            th2FileEditController.wallCheckController.wallCheck.problems.length;

        if (count == 0) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(left: mpButtonMargin),
          child: Tooltip(
            message: mpLocator.appLocalizations.th2FileEditPageWallWarnings(
              count,
            ),
            child: InkWell(
              /// The canvas keeps the focus, and so its keyboard shortcuts.
              canRequestFocus: false,
              onTap: th2FileEditController.wallCheckController.showNextProblem,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.warning_amber_rounded,
                    size: mpWallWarningsIconSize,
                    color: textStyle.color,
                  ),
                  const SizedBox(width: mpButtonMargin / 2),
                  Text('$count', style: textStyle, maxLines: 1),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
