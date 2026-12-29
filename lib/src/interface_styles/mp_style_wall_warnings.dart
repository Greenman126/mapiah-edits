// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// How many wall warnings the active scrap has, over the drawing. A press goes
/// to the next one and says here what it is, as not every style has a status
/// bar. Nothing at all while there are none.
class MPStyleWallWarnings extends StatefulWidget {
  final TH2FileEditController controller;

  const MPStyleWallWarnings({required this.controller, super.key});

  @override
  State<MPStyleWallWarnings> createState() => _MPStyleWallWarningsState();
}

class _MPStyleWallWarningsState extends State<MPStyleWallWarnings> {
  /// What the last press said. It goes away with the next status message.
  String _message = '';

  void _showNext() {
    widget.controller.wallCheckController.showNextProblem();
    setState(() => _message = widget.controller.statusBarMessage);
  }

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;

    return Observer(
      builder: (_) {
        final int count =
            widget.controller.wallCheckController.wallCheck.problems.length;
        final bool isExplained =
            _message.isNotEmpty &&
            (widget.controller.statusBarMessage == _message);

        if (count == 0) {
          return const SizedBox.shrink();
        }

        return MPStylePill(
          child: Tooltip(
            message: mpLocator.appLocalizations.th2FileEditPageWallWarnings(
              count,
            ),
            child: InkWell(
              key: const ValueKey<String>('MPStyleWallWarnings'),

              /// The canvas keeps the focus, and so its keyboard shortcuts.
              canRequestFocus: false,
              onTap: _showNext,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: metrics.button,
                  minWidth: metrics.button,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: metrics.gap),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.warning_amber_rounded,
                        size: metrics.icon,
                        color: scope.theme.onBar,
                      ),
                      SizedBox(width: metrics.gap / 2),
                      Flexible(
                        child: Text(
                          isExplained ? _message : '$count',
                          style: TextStyle(
                            color: scope.theme.onBar,
                            fontSize: metrics.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
