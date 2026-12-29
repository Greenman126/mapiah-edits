// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math';

import 'package:mapiah/src/auxiliary/mp_wall_check_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:material_ui/material_ui.dart';

/// Marks what [MPWallCheckAux] finds, on a canvas already transformed: a ring
/// around each problem and a thin dashed line across each opening, with the
/// same size on the screen at any zoom.
class MPWallWarningsPainter extends CustomPainter {
  final MPWallCheck wallCheck;
  final double canvasScale;

  MPWallWarningsPainter({required this.wallCheck, required this.canvasScale});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint openingPaint = _strokePaint(
      color: mpWallOpeningColor,
      width: mpWallOpeningLineWidth,
    );
    final Paint haloPaint = _strokePaint(
      color: mpWallWarningHaloColor,
      width: mpWallWarningHaloWidth,
    );
    final Paint ringPaint = _strokePaint(
      color: mpWallWarningColor,
      width: mpWallWarningRingWidth,
    );
    final double radius = mpWallWarningRingRadius / canvasScale;

    for (final MPWallOpening opening in wallCheck.openings) {
      _paintDashedLine(canvas, opening, paint: openingPaint);
    }

    for (final MPWallProblem problem in wallCheck.problems) {
      canvas
        ..drawCircle(problem.position, radius, haloPaint)
        ..drawCircle(problem.position, radius, ringPaint);
    }
  }

  Paint _strokePaint({required Color color, required double width}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width / canvasScale
    ..color = color;

  void _paintDashedLine(
    Canvas canvas,
    MPWallOpening opening, {
    required Paint paint,
  }) {
    final Offset line = opening.to - opening.from;

    /// Longer dashes at a high zoom, where most of them are off the screen.
    final double step = max(
      mpWallOpeningDashStep / canvasScale,
      line.distance / mpWallOpeningMaximumDashes,
    );
    final Offset direction = line / line.distance;

    for (double start = 0; start < line.distance; start += step) {
      canvas.drawLine(
        opening.from + (direction * start),
        opening.from +
            (direction *
                min(start + (step * mpWallOpeningDashPart), line.distance)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant MPWallWarningsPainter oldDelegate) =>
      !identical(wallCheck, oldDelegate.wallCheck) ||
      (canvasScale != oldDelegate.canvasScale);
}
