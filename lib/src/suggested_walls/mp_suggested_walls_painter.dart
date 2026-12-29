// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:material_ui/material_ui.dart';

/// Draws walls that are not in the drawing yet: dashed, so nobody takes them
/// for real ones.
class MPSuggestedWallsPainter extends CustomPainter {
  /// On the screen.
  final List<Path> walls;

  const MPSuggestedWallsPainter({required this.walls});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mpSuggestedWallsHaloWidth
      ..strokeCap = StrokeCap.round
      ..color = mpSuggestedWallsHaloColor;
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mpSuggestedWallsLineWidth
      ..color = mpSuggestedWallsColor;

    for (final Path wall in walls) {
      canvas
        ..drawPath(wall, halo)
        ..drawPath(_dashed(wall), line);
    }
  }

  static Path _dashed(Path path) {
    final Path dashes = Path();

    for (final PathMetric metric in path.computeMetrics()) {
      /// Longer ones at a high zoom, where most of them are off the screen.
      final double step = (metric.length / mpSuggestedWallsMaximumDashes).clamp(
        mpSuggestedWallsDashStep,
        double.infinity,
      );

      for (double start = 0; start < metric.length; start += step) {
        dashes.addPath(
          metric.extractPath(start, start + (step * mpSuggestedWallsDashPart)),
          Offset.zero,
        );
      }
    }

    return dashes;
  }

  /// Every build has other paths.
  @override
  bool shouldRepaint(covariant MPSuggestedWallsPainter oldDelegate) => true;
}
