// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_geometry_aux.dart';
import 'package:mapiah/src/auxiliary/mp_numeric_aux.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:material_ui/material_ui.dart';

/// A generous limit: a frozen window takes minutes, a right answer
/// milliseconds.
const Duration _limit = Duration(seconds: 2);

Offset _bezierPoint(List<Offset> curve, double t) =>
    MPNumericAux.deCasteljau(curve, t);

/// On which side of the line from [start] to [end] is [point].
double _side(Offset start, Offset end, Offset point) =>
    ((end.dx - start.dx) * (point.dy - start.dy)) -
    ((end.dy - start.dy) * (point.dx - start.dx));

/// How many times [curve] goes from one side of the line to the other inside
/// the line's length, counted on many points.
int _crossingsBySampling(List<Offset> curve, Offset start, Offset end) {
  const int samples = 20000;
  final Offset direction = end - start;

  int crossings = 0;
  double previous = _side(start, end, curve.first);

  for (int i = 1; i <= samples; i++) {
    final Offset point = _bezierPoint(curve, i / samples);
    final double current = _side(start, end, point);

    if ((previous < 0) != (current < 0)) {
      final Offset fromStart = point - start;
      final double along =
          ((fromStart.dx * direction.dx) + (fromStart.dy * direction.dy)) /
          direction.distanceSquared;

      if ((along > 0.001) && (along < 0.999)) {
        crossings++;
      }
    }
    previous = current;
  }

  return crossings;
}

void main() {
  Offset randomPoint(math.Random random, double size) => Offset(
    (random.nextDouble() - 0.5) * size,
    (random.nextDouble() - 0.5) * size,
  );

  test('a curve and a straight line: every crossing is found', () {
    final math.Random random = math.Random(1);
    final List<String> failures = <String>[];

    for (int i = 0; i < 1500; i++) {
      final double size = math.pow(10, random.nextInt(6) - 1).toDouble();
      final List<Offset> curve = List<Offset>.generate(
        4,
        (_) => randomPoint(random, size),
      );
      final Offset start = randomPoint(random, size * 2);
      final Offset end = randomPoint(random, size * 2);
      final List<BezierStraightIntersection> found =
          MPGeometryAux.bezierSegmentStraightSegmentIntersection(
            curve[0],
            curve[1],
            curve[2],
            curve[3],
            start,
            end,
          );
      final int expected = _crossingsBySampling(curve, start, end);

      for (final BezierStraightIntersection crossing in found) {
        final double distance =
            (_bezierPoint(curve, crossing.tBezier) - crossing.point).distance;

        if (distance > (size * 1e-6)) {
          failures.add('$i: not on the curve, by $distance of $size');
        }
      }
      if (found.length < expected) {
        failures.add('$i: ${found.length} of $expected, $curve $start $end');
      }
    }

    expect(failures, isEmpty);
  });

  group('two curves', () {
    List<BezierBezierIntersection> intersect(List<Offset> a, List<Offset> b) =>
        MPGeometryAux.bezierBezierIntersection(
          a[0],
          a[1],
          a[2],
          a[3],
          b[0],
          b[1],
          b[2],
          b[3],
        );

    test('a crossing is on both curves, and is found once', () {
      final math.Random random = math.Random(2);
      final List<String> failures = <String>[];

      for (int i = 0; i < 400; i++) {
        final double size = math.pow(10, random.nextInt(5)).toDouble();
        final List<Offset> a = List<Offset>.generate(
          4,
          (_) => randomPoint(random, size),
        );
        final List<Offset> b = List<Offset>.generate(
          4,
          (_) => randomPoint(random, size),
        );
        final List<BezierBezierIntersection> found = intersect(a, b);

        if (found.length > 9) {
          failures.add('$i: ${found.length} crossings of two cubics, $a $b');
        }
        for (final BezierBezierIntersection crossing in found) {
          final double distance =
              (_bezierPoint(a, crossing.tA) - _bezierPoint(b, crossing.tB))
                  .distance;

          if (distance > math.max(size * 1e-3, 1e-2)) {
            failures.add('$i: $distance apart, of $size');
          }
        }
      }

      expect(failures, isEmpty);
    });

    test('curves on top of each other have no crossings, and end', () {
      final List<Offset> curve = <Offset>[
        const Offset(0, 0),
        const Offset(300, 800),
        const Offset(900, 700),
        const Offset(1000, 0),
      ];
      final Stopwatch stopwatch = Stopwatch()..start();

      /// The first half of the curve.
      final Offset middle = Offset.lerp(
        Offset.lerp(curve[0], curve[1], 0.5),
        Offset.lerp(curve[1], curve[2], 0.5),
        0.5,
      )!;
      final List<Offset> half = <Offset>[
        curve[0],
        Offset.lerp(curve[0], curve[1], 0.5)!,
        middle,
        _bezierPoint(curve, 0.5),
      ];

      expect(intersect(curve, curve), isEmpty);
      expect(intersect(curve, curve.reversed.toList()), isEmpty);
      expect(intersect(curve, half), isEmpty);
      for (final double gap in <double>[1e-6, 1e-4, 1e-2]) {
        expect(
          intersect(
            curve,
            curve.map((Offset point) => point.translate(0, gap)).toList(),
          ),
          isEmpty,
        );
      }
      expect(stopwatch.elapsed, lessThan(_limit));
    });
  });

  test('the bounding box of a curve holds it, and no more', () {
    final math.Random random = math.Random(3);

    for (int i = 0; i < 1000; i++) {
      final double size = math.pow(10, random.nextInt(8) - 3).toDouble();
      final List<Offset> curve = List<Offset>.generate(
        4,
        (_) => randomPoint(random, size),
      );
      final Rect box = THBezierCurveLineSegment(
        parentMPID: 1,
        controlPoint1: THPositionPart(coordinates: curve[1]),
        controlPoint2: THPositionPart(coordinates: curve[2]),
        endPoint: THPositionPart(coordinates: curve[3]),
      ).bezierBoundingBoxExtrema(curve);
      final Rect sampled = MPNumericAux.boundingBoxFromOffsets(
        List<Offset>.generate(1001, (int j) => _bezierPoint(curve, j / 1000)),
      );
      final double margin = size * 1e-4;

      expect(box.left, closeTo(sampled.left, margin), reason: '$i $curve');
      expect(box.top, closeTo(sampled.top, margin), reason: '$i $curve');
      expect(box.right, closeTo(sampled.right, margin), reason: '$i $curve');
      expect(box.bottom, closeTo(sampled.bottom, margin), reason: '$i $curve');
    }
  });

  test('the closest point of a curve is found', () {
    final math.Random random = math.Random(4);
    final List<String> failures = <String>[];

    for (int i = 0; i < 300; i++) {
      final List<Offset> curve = List<Offset>.generate(
        4,
        (_) => randomPoint(random, 1000),
      );
      final Offset point = randomPoint(random, 1500);
      final double found =
          (_bezierPoint(
                    curve,
                    MPNumericAux.closestBezierT(
                      controlPoints: curve,
                      point: point,
                    ),
                  ) -
                  point)
              .distance;

      double best = double.infinity;

      for (int j = 0; j <= 2000; j++) {
        best = math.min(best, (_bezierPoint(curve, j / 2000) - point).distance);
      }
      if (found > (best + 1)) {
        failures.add('$i: $found instead of $best');
      }
    }

    expect(failures, isEmpty);
  });
}
