// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/src/auxiliary/mp_wall_check_aux.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/painters/mp_wall_warnings_painter.dart';
import 'package:mapiah/src/painters/th_elements_painter.dart';
import 'package:material_ui/material_ui.dart';

/// The marks of the wall warnings of the active scrap, on the canvas.
class MPWallWarningsWidget extends StatelessWidget {
  final TH2FileEditController th2FileEditController;

  const MPWallWarningsWidget({
    required super.key,
    required this.th2FileEditController,
  });

  @override
  Widget build(BuildContext context) {
    return Observer(
      builder: (_) {
        final MPWallCheck wallCheck =
            th2FileEditController.wallCheckController.wallCheck;

        if (wallCheck.isEmpty) {
          return const SizedBox.shrink();
        }

        th2FileEditController.redrawTriggerAllElements;

        return RepaintBoundary(
          child: CustomPaint(
            painter: THElementsPainter(
              painters: <CustomPainter>[
                MPWallWarningsPainter(
                  wallCheck: wallCheck,
                  canvasScale: th2FileEditController.canvasScale,
                ),
              ],
              th2FileEditController: th2FileEditController,
            ),
            size: th2FileEditController.screenSize,
          ),
        );
      },
    );
  }
}
