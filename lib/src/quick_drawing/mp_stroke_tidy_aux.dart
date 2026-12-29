// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_freehand_line_aux.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';

/// Turns the points of a shaky freehand stroke into a clean line.
///
/// The sizes below are in logical pixels, since a hand shakes on the screen
/// and not in the cave: they are turned into the units of the drawing with
/// the zoom in use while the line was drawn.
class MPStrokeTidyAux {
  /// Between the points the stroke is measured at.
  static const double _step = 3;

  /// How far the smoothing reaches: what a hand shakes is shorter than this.
  static const double _smoothingReach = 9;

  /// At each side of a point, what tells whether the line turns there.
  static const double _cornerReach = 18;
  static const double _cornerAngle = math.pi * 0.36;

  /// How far a curve may be from the smoothed stroke.
  static const double _curveTolerance = 1.5;

  /// A stroke as close as this to a straight line is one. A long line may be
  /// further from it than a short one.
  static const double _straightTolerance = 4;
  static const double _straightToleranceByLength = 0.02;

  /// How far the stroke may be from the straight lines that replace it.
  static const double _cornersTolerance = 9;
  static const double _cornersToleranceByLength = 0.04;
  static const double _cornersToleranceMax = 24;

  static const int _maxResampledPoints = 6000;
  static const int _maxFitIterations = 6;

  /// The segments of the line that replaces the stroke through
  /// [canvasPoints], the first one being where it starts. It always starts
  /// and ends where the stroke does. Null when the stroke has less than two
  /// different points.
  ///
  /// [pixel] is the size of a logical pixel on the drawing.
  static List<THLineSegment>? tidy({
    required List<Offset> canvasPoints,
    required MPLineFinish finish,
    required double pixel,
    required int lineMPID,
    required int decimalPositions,
  }) {
    final List<Offset> points =
        MPFreehandLineAux.removeConsecutiveDuplicatePoints(canvasPoints);

    if (points.length < 2) {
      return null;
    }

    if (finish == MPLineFinish.asDrawn) {
      return MPFreehandLineAux.buildStraightLineSegments(
        canvasPoints: points,
        lineMPID: lineMPID,
        decimalPositions: decimalPositions,
      );
    }

    final List<List<Offset>> curves = (finish == MPLineFinish.straight)
        ? _straighten(points, pixel)
        : _smooth(points, pixel);
    THPositionPart position(Offset point) =>
        THPositionPart(coordinates: point, decimalPositions: decimalPositions);

    return <THLineSegment>[
      THStraightLineSegment(
        parentMPID: lineMPID,
        endPoint: position(points.first),
      ),
      for (final List<Offset> curve in curves)
        if (curve.length == 2)
          THStraightLineSegment(
            parentMPID: lineMPID,
            endPoint: position(curve.last),
          )
        else
          THBezierCurveLineSegment(
            parentMPID: lineMPID,
            controlPoint1: position(curve[1]),
            controlPoint2: position(curve[2]),
            endPoint: position(curve[3]),
          ),
    ];
  }

  /// Straight lines, each with its two ends, between the turns of [points].
  static List<List<Offset>> _straighten(List<Offset> points, double pixel) {
    final Rect bounds = _boundsOf(points);
    final double tolerance = math.min(
      math.max(
        _cornersTolerance * pixel,
        bounds.size.bottomRight(Offset.zero).distance *
            _cornersToleranceByLength,
      ),
      _cornersToleranceMax * pixel,
    );
    final List<Offset> corners = _isStraight(points, pixel)
        ? <Offset>[points.first, points.last]
        : _cornersOf(points, tolerance);

    return <List<Offset>>[
      for (int i = 1; i < corners.length; i++)
        <Offset>[corners[i - 1], corners[i]],
    ];
  }

  /// Curves, each with its two ends and its two control points between them,
  /// that follow [points] without their tremor. The sharp turns stay sharp,
  /// and what is almost straight between them becomes a straight line, with
  /// its two ends only.
  static List<List<Offset>> _smooth(List<Offset> points, double pixel) {
    if (_isStraight(points, pixel)) {
      return <List<Offset>>[
        <Offset>[points.first, points.last],
      ];
    }

    final double length = _lengthOf(points);
    final double step = math.max(_step * pixel, length / _maxResampledPoints);
    final List<Offset> even = _resample(points, step);
    final int reach = math.max(1, (_cornerReach * pixel / step).round());
    final List<int> turns = <int>[0, ..._turnsOf(even, reach), even.length - 1];
    final List<List<Offset>> curves = <List<Offset>>[];

    for (int i = 1; i < turns.length; i++) {
      final List<Offset> part = even.sublist(turns[i - 1], turns[i] + 1);

      if (part.length < 2) {
        continue;
      }
      if (_isStraight(part, pixel)) {
        curves.add(<Offset>[part.first, part.last]);
      } else {
        final List<Offset> smoothed = _withoutTremor(
          part,
          sigma: _smoothingReach * pixel / step,
        );

        _fit(
          smoothed,
          _directionAt(smoothed, isStart: true),
          _directionAt(smoothed, isStart: false),
          _curveTolerance * pixel,
          curves,
        );
      }
    }

    return curves;
  }

  static bool _isStraight(List<Offset> points, double pixel) {
    final double chord = (points.last - points.first).distance;
    final double tolerance = math.max(
      _straightTolerance * pixel,
      chord * _straightToleranceByLength,
    );

    return (chord > tolerance) &&
        points.every(
          (Offset point) =>
              _distanceToSegment(point, points.first, points.last) <= tolerance,
        );
  }

  /// Points at the same distance along the line, its ends included.
  static List<Offset> _resample(List<Offset> points, double step) {
    final int count = math.max(2, (_lengthOf(points) / step).round());
    final double spacing = _lengthOf(points) / count;
    final List<Offset> result = <Offset>[points.first];
    double next = spacing;
    double walked = 0;

    for (int i = 1; i < points.length; i++) {
      final double length = (points[i] - points[i - 1]).distance;

      while ((next <= walked + length) && (result.length < count)) {
        result.add(
          Offset.lerp(points[i - 1], points[i], (next - walked) / length)!,
        );
        next += spacing;
      }
      walked += length;
    }
    result.add(points.last);

    return result;
  }

  /// The places, but the ends, where the line turns sharply.
  static List<int> _turnsOf(List<Offset> points, int reach) {
    final List<double> angles = List<double>.filled(points.length, 0);

    for (int i = reach; i < points.length - reach; i++) {
      angles[i] = _angleBetween(
        points[i] - points[i - reach],
        points[i + reach] - points[i],
      );
    }

    final List<int> turns = <int>[];

    for (int i = reach; i < points.length - reach; i++) {
      if (angles[i] < _cornerAngle) {
        continue;
      }

      bool isSharpest = true;

      for (int j = i - reach; j <= i + reach; j++) {
        if ((angles[j] > angles[i]) || ((angles[j] == angles[i]) && (j < i))) {
          isSharpest = false;

          break;
        }
      }
      if (isSharpest) {
        turns.add(i);
      }
    }

    return turns;
  }

  /// Each point becomes the mean of those around it, the closest ones the
  /// most. Beyond an end, the line is taken to go on turned half a turn
  /// around it, which keeps the end where it is.
  static List<Offset> _withoutTremor(
    List<Offset> points, {
    required double sigma,
  }) {
    final int last = points.length - 1;
    final int reach = math.min((sigma * 3).ceil(), last);
    final List<double> weights = <double>[
      for (int i = 0; i <= reach; i++) math.exp(-(i * i) / (2 * sigma * sigma)),
    ];

    Offset at(int i) {
      if (i < 0) {
        return points.first * 2 - points[-i];
      }
      if (i > last) {
        return points.last * 2 - points[last * 2 - i];
      }

      return points[i];
    }

    return <Offset>[
      points.first,
      for (int i = 1; i < last; i++)
        () {
          Offset sum = points[i];
          double weight = 1;

          for (int j = 1; j <= reach; j++) {
            sum += (at(i - j) + at(i + j)) * weights[j];
            weight += weights[j] * 2;
          }

          return sum / weight;
        }(),
      points.last,
    ];
  }

  /// Adds to [curves] the fewest cubic curves that stay within [tolerance]
  /// of [points], one after the other without a corner between them.
  ///
  /// P. J. Schneider, "An Algorithm for Automatically Fitting Digitized
  /// Curves", Graphics Gems, 1990.
  static void _fit(
    List<Offset> points,
    Offset startDirection,
    Offset endDirection,
    double tolerance,
    List<List<Offset>> curves,
  ) {
    final Offset start = points.first;
    final Offset end = points.last;

    if (points.length <= 3) {
      final double handle = (end - start).distance / 3;

      curves.add(<Offset>[
        start,
        start + startDirection * handle,
        end + endDirection * handle,
        end,
      ]);

      return;
    }

    final double length = _lengthOf(points);
    final List<double> places = <double>[0];

    for (int i = 1; i < points.length; i++) {
      places.add(places.last + (points[i] - points[i - 1]).distance / length);
    }

    int worst = points.length ~/ 2;

    for (int iteration = 0; iteration <= _maxFitIterations; iteration++) {
      final List<Offset> curve = _bestCurve(
        points,
        places,
        startDirection,
        endDirection,
      );
      double worstDistance = 0;

      for (int i = 1; i < points.length - 1; i++) {
        final double distance =
            (_pointOf(curve, places[i]) - points[i]).distance;

        if (distance > worstDistance) {
          worstDistance = distance;
          worst = i;
        }
      }
      if (worstDistance <= tolerance) {
        curves.add(curve);

        return;
      }
      if (worstDistance > tolerance * 6) {
        break;
      }
      for (int i = 1; i < points.length - 1; i++) {
        places[i] = _closerPlace(curve, points[i], places[i]);
      }
    }

    worst = worst.clamp(1, points.length - 2);

    final Offset direction = _unit(points[worst - 1] - points[worst + 1]);

    _fit(
      points.sublist(0, worst + 1),
      startDirection,
      direction,
      tolerance,
      curves,
    );
    _fit(points.sublist(worst), -direction, endDirection, tolerance, curves);
  }

  /// The curve with those directions at its ends that is the closest, by
  /// least squares, to [points] at [places].
  static List<Offset> _bestCurve(
    List<Offset> points,
    List<double> places,
    Offset startDirection,
    Offset endDirection,
  ) {
    final Offset start = points.first;
    final Offset end = points.last;
    double c00 = 0;
    double c01 = 0;
    double c11 = 0;
    double x0 = 0;
    double x1 = 0;

    for (int i = 0; i < points.length; i++) {
      final double t = places[i];
      final double u = 1 - t;
      final double b1 = 3 * t * u * u;
      final double b2 = 3 * t * t * u;
      final Offset a0 = startDirection * b1;
      final Offset a1 = endDirection * b2;
      final Offset rest =
          points[i] - start * ((u * u * u) + b1) - end * ((t * t * t) + b2);

      c00 += _dot(a0, a0);
      c01 += _dot(a0, a1);
      c11 += _dot(a1, a1);
      x0 += _dot(a0, rest);
      x1 += _dot(a1, rest);
    }

    final double chord = (end - start).distance;
    final double determinant = (c00 * c11) - (c01 * c01);
    double startHandle = 0;
    double endHandle = 0;

    if (determinant.abs() > 1e-12) {
      startHandle = ((x0 * c11) - (x1 * c01)) / determinant;
      endHandle = ((c00 * x1) - (c01 * x0)) / determinant;
    }

    /// Handles that go backwards or that are too long make loops.
    final double length = _lengthOf(points);

    if ((startHandle < chord * 1e-3) ||
        (endHandle < chord * 1e-3) ||
        (startHandle > length) ||
        (endHandle > length)) {
      startHandle = chord / 3;
      endHandle = chord / 3;
    }

    return <Offset>[
      start,
      start + startDirection * startHandle,
      end + endDirection * endHandle,
      end,
    ];
  }

  static Offset _pointOf(List<Offset> curve, double t) {
    final double u = 1 - t;

    return curve[0] * (u * u * u) +
        curve[1] * (3 * t * u * u) +
        curve[2] * (3 * t * t * u) +
        curve[3] * (t * t * t);
  }

  /// One step of Newton and Raphson towards the place of [curve] that is the
  /// closest to [point].
  static double _closerPlace(List<Offset> curve, Offset point, double t) {
    final double u = 1 - t;
    final Offset d1 = curve[1] - curve[0];
    final Offset d2 = curve[2] - curve[1];
    final Offset d3 = curve[3] - curve[2];
    final Offset distance = _pointOf(curve, t) - point;
    final Offset first = (d1 * (u * u) + d2 * (2 * t * u) + d3 * (t * t)) * 3;
    final Offset second = ((d2 - d1) * u + (d3 - d2) * t) * 6;
    final double divisor = _dot(first, first) + _dot(distance, second);

    if (divisor.abs() < 1e-12) {
      return t;
    }

    return (t - (_dot(distance, first) / divisor)).clamp(0.0, 1.0);
  }

  /// Towards the inside of the line, from one of its ends.
  static Offset _directionAt(List<Offset> points, {required bool isStart}) {
    final int reach = math.min(2, points.length - 1);

    return isStart
        ? _unit(points[reach] - points.first)
        : _unit(points[points.length - 1 - reach] - points.last);
  }

  /// The points left by the Douglas-Peucker method.
  static List<Offset> _cornersOf(List<Offset> points, double tolerance) {
    final List<bool> isKept = List<bool>.filled(points.length, false);
    final List<(int, int)> pending = <(int, int)>[(0, points.length - 1)];

    isKept.first = true;
    isKept.last = true;
    while (pending.isNotEmpty) {
      final (int start, int end) = pending.removeLast();
      double farthest = tolerance;
      int? corner;

      for (int i = start + 1; i < end; i++) {
        final double distance = _distanceToSegment(
          points[i],
          points[start],
          points[end],
        );

        if (distance > farthest) {
          farthest = distance;
          corner = i;
        }
      }
      if (corner != null) {
        isKept[corner] = true;
        pending
          ..add((start, corner))
          ..add((corner, end));
      }
    }

    return <Offset>[
      for (int i = 0; i < points.length; i++)
        if (isKept[i]) points[i],
    ];
  }

  static double _distanceToSegment(Offset point, Offset start, Offset end) {
    final Offset along = end - start;
    final double lengthSquared = along.distanceSquared;

    if (lengthSquared == 0) {
      return (point - start).distance;
    }

    final double t = (_dot(point - start, along) / lengthSquared).clamp(
      0.0,
      1.0,
    );

    return (point - start - along * t).distance;
  }

  static double _lengthOf(List<Offset> points) {
    double length = 0;

    for (int i = 1; i < points.length; i++) {
      length += (points[i] - points[i - 1]).distance;
    }

    return length;
  }

  static Rect _boundsOf(List<Offset> points) {
    Rect bounds = Rect.fromPoints(points.first, points.first);

    for (final Offset point in points) {
      bounds = bounds.expandToInclude(Rect.fromPoints(point, point));
    }

    return bounds;
  }

  static double _angleBetween(Offset a, Offset b) {
    final double lengths = a.distance * b.distance;

    return (lengths == 0)
        ? 0
        : math.acos((_dot(a, b) / lengths).clamp(-1.0, 1.0));
  }

  static double _dot(Offset a, Offset b) => (a.dx * b.dx) + (a.dy * b.dy);

  static Offset _unit(Offset offset) =>
      (offset.distance == 0) ? Offset.zero : offset / offset.distance;
}
