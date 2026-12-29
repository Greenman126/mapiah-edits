// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_bezier_fit_aux.dart';
import 'package:mapiah/src/auxiliary/mp_simplify_bezier_to_bezier.dart';

/// Splits [curve] in [count] curves that draw exactly the same.
List<MPCubicBez> _split(MPCubicBez curve, int count) {
  final List<MPCubicBez> parts = <MPCubicBez>[];

  MPCubicBez rest = curve;

  for (int remaining = count; remaining > 1; remaining--) {
    final double t = 1 / remaining;
    final MPFitPoint a = rest.p0.lerp(rest.p1, t);
    final MPFitPoint b = rest.p1.lerp(rest.p2, t);
    final MPFitPoint c = rest.p2.lerp(rest.p3, t);
    final MPFitPoint d = a.lerp(b, t);
    final MPFitPoint e = b.lerp(c, t);
    final MPFitPoint middle = d.lerp(e, t);

    parts.add(MPCubicBez(rest.p0, a, d, middle));
    rest = MPCubicBez(middle, e, c, rest.p3);
  }

  return parts..add(rest);
}

/// A line with [count] short curves, as a hand drawing makes.
List<MPCubicBez> _handDrawnLine({
  required int count,
  required double noise,
  required int seed,
}) {
  const double step = 8;
  final math.Random random = math.Random(seed);
  final List<MPFitPoint> points = <MPFitPoint>[];

  double x = 0;
  double y = 0;
  double heading = 0;
  double curvature = 0;

  for (int i = 0; i <= count; i++) {
    points.add(
      MPFitPoint(
        x + (noise * (random.nextDouble() - 0.5)),
        y + (noise * (random.nextDouble() - 0.5)),
      ),
    );
    curvature = (curvature * 0.93) + ((random.nextDouble() - 0.5) * 0.08);
    heading += curvature;
    x += step * math.cos(heading);
    y += step * math.sin(heading);
  }

  MPVec2 handle(int i) =>
      (points[math.min(count, i + 1)] - points[math.max(0, i - 1)]) / 6;

  return List<MPCubicBez>.generate(
    count,
    (int i) => MPCubicBez(
      points[i],
      points[i] + handle(i),
      points[i + 1] + (-handle(i + 1)),
      points[i + 1],
    ),
  );
}

/// The largest distance from a point of [from] to the line [to].
double _deviation(List<MPCubicBez> from, List<MPCubicBez> to) {
  const int samples = 32;
  final List<MPFitPoint> points = <MPFitPoint>[
    to.first.p0,
    for (final MPCubicBez curve in to)
      for (int i = 1; i <= samples; i++) curve.eval(i / samples),
  ];

  double deviation = 0;

  for (final MPCubicBez curve in from) {
    for (int i = 0; i <= 8; i++) {
      final MPFitPoint point = curve.eval(i / 8);

      double nearest = double.infinity;

      for (int j = 1; j < points.length; j++) {
        nearest = math.min(
          nearest,
          Line(points[j - 1], points[j]).nearestDistanceSq(point),
        );
      }
      deviation = math.max(deviation, math.sqrt(nearest));
    }
  }

  return deviation;
}

/// The arc length of [curve] up to [t], from many short straight lines.
double _lengthUntil(MPCubicBez curve, double t) {
  const int steps = 20000;

  double length = 0;
  MPFitPoint previous = curve.p0;

  for (int i = 1; i <= steps; i++) {
    final MPFitPoint point = curve.eval(t * i / steps);

    length += (point - previous).hypot();
    previous = point;
  }

  return length;
}

/// How much the direction of the line changes in total, in radians.
double _totalTurning(List<MPCubicBez> line) {
  const int samples = 64;

  double turning = 0;
  MPVec2? previous;

  for (final MPCubicBez curve in line) {
    for (int i = 0; i < samples; i++) {
      final MPVec2 direction = curve.deriv((i + 0.5) / samples);

      if (previous != null) {
        turning += math
            .atan2(previous.cross(direction), previous.dot(direction))
            .abs();
      }
      previous = direction;
    }
  }

  return turning;
}

void main() {
  const MPCubicBez Function(MPFitPoint, MPFitPoint, MPFitPoint, MPFitPoint)
  curve = MPCubicBez.new;
  final Map<String, MPCubicBez> curves = <String, MPCubicBez>{
    'arch': curve(
      const MPFitPoint(0, 0),
      const MPFitPoint(30, 80),
      const MPFitPoint(120, 100),
      const MPFitPoint(200, -20),
    ),
    'S': curve(
      const MPFitPoint(0, 0),
      const MPFitPoint(100, 0),
      const MPFitPoint(200, 100),
      const MPFitPoint(300, 100),
    ),
    'far from the origin': curve(
      const MPFitPoint(50000, -80000),
      const MPFitPoint(50030, -79920),
      const MPFitPoint(50120, -79900),
      const MPFitPoint(50200, -80020),
    ),
  };

  group('quadrature', () {
    test('integrates the powers of x over [-1, 1] exactly', () {
      for (int power = 0; power <= 31; power++) {
        double sum = 0;

        for (final (double weight, double node) in mpGaussLegendre16) {
          sum += weight * math.pow(node, power);
        }

        expect(
          sum,
          closeTo(power.isEven ? (2 / (power + 1)) : 0, 1e-14),
          reason: 'x^$power',
        );
      }
    });

    test('the parameter found at an arc length has that length before it', () {
      for (final MapEntry<String, MPCubicBez> entry in curves.entries) {
        final double length = entry.value.arclen(0);

        for (final double t in <double>[0.05, 0.3, 0.5, 0.77, 0.99]) {
          final double before = _lengthUntil(entry.value, t);

          expect(
            entry.value.invArclen(before, 0),
            closeTo(t, 1e-6),
            reason: '${entry.key}, $length long, at $t',
          );
        }
      }
    });
  });

  group('merging curves', () {
    for (final MapEntry<String, MPCubicBez> entry in curves.entries) {
      test('the pieces of one curve become that curve: ${entry.key}', () {
        for (final int count in <int>[2, 3, 4, 8, 40]) {
          final List<MPCubicBez> merged = mpSimplifyCubicChain(
            _split(entry.value, count),
            accuracy: 0.01,
          );

          expect(merged, hasLength(1), reason: '$count pieces');
          expect(_deviation(<MPCubicBez>[entry.value], merged), lessThan(0.05));
        }
      });
    }

    test('a hand-drawn line keeps its shape with a tenth of the points', () {
      for (final (int seed, double noise) in <(int, double)>[
        (1, 0),
        (2, 0.3),
        (3, 1),
      ]) {
        final List<MPCubicBez> line = _handDrawnLine(
          count: 300,
          noise: noise,
          seed: seed,
        );
        final List<MPCubicBez> merged = mpSimplifyCubicChain(line, accuracy: 1);

        expect(merged.length, lessThan(30));
        expect(_deviation(line, merged), lessThan(1.1));
        expect(_deviation(merged, line), lessThan(1.1));

        /// A curve that goes back and forth along the line would be near it
        /// at every point too.
        expect(_totalTurning(merged), lessThanOrEqualTo(_totalTurning(line)));
      }
    });

    test('no control point falls on its end point', () {
      final List<MPCubicBez> merged = mpSimplifyCubicChain(
        _handDrawnLine(count: 300, noise: 1, seed: 4),
        accuracy: 3,
      );

      for (final MPCubicBez curve in merged) {
        expect((curve.p1 - curve.p0).hypot(), greaterThan(0.1));
        expect((curve.p3 - curve.p2).hypot(), greaterThan(0.1));
      }
    });

    test('a detail between two long curves is kept', () {
      /// 60 curves along a straight line, with a bump on a single one.
      final List<MPFitPoint> points = List<MPFitPoint>.generate(
        61,
        (int i) => MPFitPoint(i * 10, (i == 31) ? 4 : 0),
      );
      final List<MPCubicBez> line = List<MPCubicBez>.generate(
        60,
        (int i) => MPCubicBez(
          points[i],
          points[i] + const MPVec2(3, 0),
          points[i + 1] + const MPVec2(-3, 0),
          points[i + 1],
        ),
      );

      expect(
        _deviation(line, mpSimplifyCubicChain(line, accuracy: 0.5)),
        lessThan(0.6),
      );
    });

    test('a corner is kept', () {
      final MPCubicBez arch = curves['arch']!;
      final List<MPCubicBez> line = <MPCubicBez>[
        ..._split(arch, 5),
        ..._split(
          MPCubicBez(
            arch.p3,
            arch.p3 + const MPVec2(10, 60),
            arch.p3 + const MPVec2(60, 90),
            arch.p3 + const MPVec2(120, 90),
          ),
          5,
        ),
      ];
      final List<MPCubicBez> merged = mpSimplifyCubicChain(line, accuracy: 50);

      expect(merged, hasLength(2));
      expect(merged.first.p3.x, closeTo(arch.p3.x, 1e-9));
      expect(merged.first.p3.y, closeTo(arch.p3.y, 1e-9));
    });
  });
}
