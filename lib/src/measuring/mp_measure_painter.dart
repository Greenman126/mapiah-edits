// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:material_ui/material_ui.dart';

/// Draws a measurement on the screen: a line through its places and, beside
/// each part of it, its text.
class MPMeasurePainter extends CustomPainter {
  /// On the screen.
  final List<Offset> points;

  /// One for each part between two of [points].
  final List<String> labels;

  const MPMeasurePainter({required this.points, required this.labels});

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = Path()..addPolygon(points, false);
    final Paint halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mpMeasureHaloWidth
      ..strokeCap = StrokeCap.round
      ..color = mpMeasureHaloColor;
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mpMeasureLineWidth
      ..color = mpMeasureColor;
    final Paint fill = Paint()..color = mpMeasureHaloColor;

    canvas
      ..drawPath(path, halo)
      ..drawPath(path, line);

    for (final Offset point in points) {
      canvas
        ..drawCircle(point, mpMeasurePointRadius, fill)
        ..drawCircle(point, mpMeasurePointRadius, line);
    }

    for (final (int index, String label) in labels.indexed) {
      _paintLabel(canvas, label, from: points[index], to: points[index + 1]);
    }
  }

  /// Not on a part too short for it to be beside.
  void _paintLabel(
    Canvas canvas,
    String label, {
    required Offset from,
    required Offset to,
  }) {
    if ((to - from).distance < mpMeasureShortestLabeledPart) {
      return;
    }

    final TextPainter text = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: mpMeasureLabelTextColor,
          fontSize: mpMeasureLabelFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final Rect box = Rect.fromCenter(
      center: Offset.lerp(from, to, 0.5)!,
      width: text.width + (2 * mpMeasureLabelPadding),
      height: text.height + mpMeasureLabelPadding,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(box.height / 2)),
      Paint()..color = mpMeasureColor,
    );
    text
      ..paint(canvas, box.center - Offset(text.width / 2, text.height / 2))
      ..dispose();
  }

  /// Every build has other lists.
  @override
  bool shouldRepaint(covariant MPMeasurePainter oldDelegate) => true;
}
