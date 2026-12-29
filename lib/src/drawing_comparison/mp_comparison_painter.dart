// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui' as ui;

import 'package:mapiah/src/drawing_comparison/mp_drawing_comparison.dart';
import 'package:material_ui/material_ui.dart';

/// The part of the drawings that all their views show, so that they move
/// together.
class MPComparisonView extends ChangeNotifier {
  static const double _maxZoom = 60;
  static const double _margin = 0.92;

  /// What both versions take, in canvas coordinates.
  final Rect bounds;
  Offset _center;

  /// How much bigger than the whole drawing.
  double _zoom = 1;

  MPComparisonView(this.bounds) : _center = bounds.center;

  double get zoom => _zoom;

  double scaleFor(Size size) {
    final double horizontal = size.width / bounds.width;
    final double vertical = size.height / bounds.height;

    return ((horizontal < vertical) ? horizontal : vertical) * _margin * _zoom;
  }

  /// From canvas coordinates, whose Y axis points up, to those of a view of
  /// [size].
  void transform(Canvas canvas, Size size) {
    final double scale = scaleFor(size);

    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale, -scale)
      ..translate(-_center.dx, -_center.dy);
  }

  void moveBy(Offset delta, Size size) {
    final double scale = scaleFor(size);

    _moveTo(_center - Offset(delta.dx / scale, -delta.dy / scale));
  }

  /// Zooms by [factor] and keeps what is under [focus] there.
  void zoomBy(double factor, Offset focus, Size size) {
    final Offset fromCenter = focus - size.center(Offset.zero);
    final double before = scaleFor(size);

    _zoom = (_zoom * factor).clamp(1, _maxZoom);

    final double after = scaleFor(size);
    final double part = (1 / before) - (1 / after);

    _moveTo(_center + Offset(fromCenter.dx * part, -fromCenter.dy * part));
  }

  void showAll() {
    _zoom = 1;
    _moveTo(bounds.center);
  }

  /// Shows [area] with some of what is around it.
  void show(Rect area) {
    final Rect around = area.inflate(bounds.longestSide * 0.06);

    _zoom = <double>[
      bounds.width / around.width,
      bounds.height / around.height,
    ].reduce((double a, double b) => (a < b) ? a : b).clamp(1, _maxZoom);
    _moveTo(area.center);
  }

  void _moveTo(Offset center) {
    _center = Offset(
      center.dx.clamp(bounds.left, bounds.right),
      center.dy.clamp(bounds.top, bounds.bottom),
    );
    notifyListeners();
  }
}

/// Which versions one view shows.
enum MPComparisonSide { before, after, both }

abstract final class MPComparisonColors {
  static const Color added = Color(0xFF1E9E44);
  static const Color removed = Color(0xFFD62828);
  static const Color changed = Color(0xFF2F6FE0);

  static Color of(MPDifferenceKind kind) => switch (kind) {
    MPDifferenceKind.added => added,
    MPDifferenceKind.removed => removed,
    MPDifferenceKind.changed => changed,
  };
}

/// One version, or the one now over what the earlier one had different, with
/// the differences marked.
class MPComparisonPainter extends CustomPainter {
  static const double _haloWidth = 11;
  static const double _focusWidth = 2.5;

  /// The drawing, in canvas coordinates.
  final ui.Picture picture;
  final List<MPDrawingDifference> differences;
  final MPDrawingDifference? focused;
  final MPComparisonSide side;
  final MPComparisonView view;

  MPComparisonPainter({
    required this.picture,
    required this.differences,
    required this.focused,
    required this.side,
    required this.view,
  }) : super(repaint: view);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    view.transform(canvas, size);

    final double pixel = 1 / view.scaleFor(size);

    for (final MPDrawingDifference difference in differences) {
      _paintHalo(canvas, difference, pixel);
    }
    canvas.drawPicture(picture);

    if (side == MPComparisonSide.both) {
      for (final MPDrawingDifference difference in differences) {
        _paintBefore(canvas, difference, pixel);
      }
    }

    final MPDrawingDifference? focused = this.focused;

    if (focused != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          focused.bounds.inflate(16 * pixel),
          Radius.circular(8 * pixel),
        ),
        Paint()
          ..color = MPComparisonColors.of(focused.kind)
          ..style = PaintingStyle.stroke
          ..strokeWidth = _focusWidth * pixel,
      );
    }
    canvas.restore();
  }

  void _paintHalo(Canvas canvas, MPDrawingDifference difference, double pixel) {
    final MPComparedElement? element = (side == MPComparisonSide.before)
        ? difference.before
        : difference.after;

    if (element == null) {
      return;
    }

    final Paint paint = Paint()
      ..color = MPComparisonColors.of(difference.kind).withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _haloWidth * pixel
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (element.isPoint) {
      canvas.drawCircle(
        element.positions.first,
        _haloWidth * pixel,
        paint..style = PaintingStyle.fill,
      );
    }
    for (final Path path in element.paths) {
      canvas.drawPath(path, paint);
    }
  }

  /// What the earlier version had there, as thin lines.
  void _paintBefore(
    Canvas canvas,
    MPDrawingDifference difference,
    double pixel,
  ) {
    final MPComparedElement? element = difference.before;

    if ((element == null) ||
        (difference.details.length == 1 &&
            difference.details.contains(MPChangeDetail.options))) {
      return;
    }

    final Paint paint = Paint()
      ..color = MPComparisonColors.removed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * pixel;

    if (element.isPoint) {
      final Offset position = element.positions.first;
      final Offset arm = Offset(6 * pixel, 6 * pixel);
      final Offset otherArm = Offset(6 * pixel, -6 * pixel);

      canvas
        ..drawLine(position - arm, position + arm, paint)
        ..drawLine(position - otherArm, position + otherArm, paint);

      final MPComparedElement? after = difference.after;

      if (after != null) {
        canvas.drawLine(position, after.positions.first, paint);
      }
    }
    for (final Path path in element.paths) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant MPComparisonPainter oldDelegate) =>
      !identical(picture, oldDelegate.picture) ||
      !identical(differences, oldDelegate.differences) ||
      !identical(focused, oldDelegate.focused) ||
      !identical(view, oldDelegate.view) ||
      (side != oldDelegate.side);
}
