// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math';
import 'dart:ui';

import 'package:mapiah/src/constants/mp_constants.dart';

/// Geometric intersection result for two straight segments.
typedef MPSegmentIntersection = ({Offset point, double tA, double tB});

/// Geometric intersection result for a cubic Bézier curve and a straight segment.
typedef BezierStraightIntersection = ({
  double tBezier, // Parameter on Bézier curve (0–1)
  double tLine, // Parameter on line segment (0–1)
  Offset point, // Actual intersection point
});

/// Geometric intersection result for two cubic Bézier curves.
typedef BezierBezierIntersection = ({
  double tA, // Parameter on first Bézier curve (0–1)
  double tB, // Parameter on second Bézier curve (0–1)
  Offset point, // Intersection point
});

/// Static geometry utilities used by Mapiah.
class MPGeometryAux {
  MPGeometryAux._();

  /// Returns the intersection of finite straight segments (p0,p1) and (p2,p3),
  /// or null if they do not cross strictly within both segments' interiors.
  ///
  /// Uses parametric form: P(t) = p0 + t*(p1-p0), Q(s) = p2 + s*(p3-p2).
  /// Both t and s must be in the open interval (epsilon, 1-epsilon).
  static MPSegmentIntersection? straightSegmentIntersection(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3, {
    double epsilon = mpDoubleComparisonEpsilon,
  }) {
    final double dx1 = p1.dx - p0.dx;
    final double dy1 = p1.dy - p0.dy;
    final double dx2 = p3.dx - p2.dx;
    final double dy2 = p3.dy - p2.dy;

    final double denom = (dx1 * dy2) - (dy1 * dx2);

    if (denom.abs() < epsilon) {
      return null; // parallel or collinear
    }

    final double dx0 = p2.dx - p0.dx;
    final double dy0 = p2.dy - p0.dy;

    final double tA = ((dx0 * dy2) - (dy0 * dx2)) / denom;
    final double tB = ((dx0 * dy1) - (dy0 * dx1)) / denom;

    if ((tA <= epsilon) ||
        (tA >= 1.0 - epsilon) ||
        (tB <= epsilon) ||
        (tB >= 1.0 - epsilon)) {
      return null;
    }

    final Offset point = Offset(p0.dx + (tA * dx1), p0.dy + (tA * dy1));

    return (point: point, tA: tA, tB: tB);
  }

  /// Finds intersections of a cubic Bézier curve vs. a straight line segment.
  ///
  /// Bézier: B(t) = (1-t)³·p0 + 3(1-t)²t·p1 + 3(1-t)t²·p2 + t³·p3
  /// Line: L(s) = lineStart + s·(lineEnd - lineStart)
  ///
  /// Returns a sorted list of intersections (by t on Bézier), where both
  /// t and s are strictly in the interior: (epsilon, 1-epsilon).
  /// List is empty if no valid intersections exist.
  static List<BezierStraightIntersection>
  bezierSegmentStraightSegmentIntersection(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    Offset lineStart,
    Offset lineEnd, {
    double epsilon = mpDoubleComparisonEpsilon,
  }) {
    final Offset lineDir = lineEnd - lineStart;
    final double lineLenSq = lineDir.distanceSquared;

    if (lineLenSq < epsilon * epsilon) {
      return []; // Degenerate line
    }

    // Convert line to implicit form: (lineEnd - lineStart) × (P - lineStart) = 0
    // Rearranged: `a*x + b*y + c = 0` where (a, b) is perpendicular to line direction.
    final double a = lineDir.dy;
    final double b = -lineDir.dx;
    final double c = -(a * lineStart.dx + b * lineStart.dy);

    // Substitute Bézier into implicit form to get cubic polynomial in t:
    // a*Bx(t) + b*By(t) + c = 0
    // Expanding B(t) = (1-t)³·p0 + 3(1-t)²t·p1 + 3(1-t)t²·p2 + t³·p3
    // Leads to: coeff3*t³ + coeff2*t² + coeff1*t + coeff0 = 0

    final double b0x = p0.dx;
    final double b0y = p0.dy;
    final double b1x = p1.dx;
    final double b1y = p1.dy;
    final double b2x = p2.dx;
    final double b2y = p2.dy;
    final double b3x = p3.dx;
    final double b3y = p3.dy;

    // Compute Bézier coefficients for x and y components
    final double bax = 3.0 * (b1x - b0x);
    final double bbx = 3.0 * (b2x - 2.0 * b1x + b0x);
    final double bcx = b3x - 3.0 * b2x + 3.0 * b1x - b0x;

    final double bay = 3.0 * (b1y - b0y);
    final double bby = 3.0 * (b2y - 2.0 * b1y + b0y);
    final double bcy = b3y - 3.0 * b2y + 3.0 * b1y - b0y;

    // Coefficients for cubic: a*Bx(t) + b*By(t) + c = 0
    final double coeff0 = a * b0x + b * b0y + c;
    final double coeff1 = a * bax + b * bay;
    final double coeff2 = a * bbx + b * bby;
    final double coeff3 = a * bcx + b * bcy;

    // Solve cubic polynomial
    final List<double> roots = _solveCubicPolynomial(
      coeff3,
      coeff2,
      coeff1,
      coeff0,
    );

    final List<BezierStraightIntersection> results = [];

    for (final double t in roots) {
      // Check if t is in interior (epsilon, 1-epsilon)
      if (t <= epsilon || t >= 1.0 - epsilon) {
        continue;
      }

      // Compute Bézier point at t
      final double oneMinusT = 1.0 - t;
      final double oneMinusT2 = oneMinusT * oneMinusT;
      final double t2 = t * t;

      final Offset bezierPoint = Offset(
        oneMinusT2 * oneMinusT * b0x +
            3.0 * oneMinusT2 * t * b1x +
            3.0 * oneMinusT * t2 * b2x +
            t2 * t * b3x,
        oneMinusT2 * oneMinusT * b0y +
            3.0 * oneMinusT2 * t * b1y +
            3.0 * oneMinusT * t2 * b2y +
            t2 * t * b3y,
      );

      // Compute parameter s on line
      // We need to project (bezierPoint - lineStart) onto lineDir
      final Offset toPoint = bezierPoint - lineStart;
      final double s =
          (toPoint.dx * lineDir.dx + toPoint.dy * lineDir.dy) / lineLenSq;

      // Check if s is in interior (epsilon, 1-epsilon)
      if (s <= epsilon || s >= 1.0 - epsilon) {
        continue;
      }

      // Compute actual intersection point on line (for numerical stability)
      final Offset linePoint = lineStart + lineDir * s;

      results.add((tBezier: t, tLine: s, point: linePoint));
    }

    // Sort by t (travel order along Bézier curve)
    results.sort(
      (BezierStraightIntersection a, BezierStraightIntersection b) =>
          a.tBezier.compareTo(b.tBezier),
    );

    return results;
  }

  /// Finds the crossings of two cubic Bézier curves.
  ///
  /// Both curves are halved where their bounding boxes touch, until the pieces
  /// are almost straight. The crossing of two such pieces is then refined on
  /// the curves themselves.
  ///
  /// Returns a list of intersections sorted by tA, where both tA and tB are
  /// strictly in the interior (epsilon, 1-epsilon).
  /// Returns an empty list when the curves do not intersect, and also when they
  /// lie on top of each other: such curves share a stretch, not points.
  static List<BezierBezierIntersection> bezierBezierIntersection(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    Offset q0,
    Offset q1,
    Offset q2,
    Offset q3, {
    double epsilon = mpDoubleComparisonEpsilon,
  }) {
    final _BezierPiece curveA = _BezierPiece(p0, p1, p2, p3, 0.0, 1.0);
    final _BezierPiece curveB = _BezierPiece(q0, q1, q2, q3, 0.0, 1.0);
    final double flatness =
        max(curveA.size, curveB.size) * mpBezierBezierRelativeFlatness;
    final List<BezierBezierIntersection> found = <BezierBezierIntersection>[];
    final List<(_BezierPiece, _BezierPiece)> pending =
        <(_BezierPiece, _BezierPiece)>[(curveA, curveB)];

    while (pending.isNotEmpty) {
      final (_BezierPiece a, _BezierPiece b) = pending.removeLast();

      if (!a.touches(b)) {
        continue;
      }

      final bool splitsA = a.deviation > flatness;
      final bool splitsB = b.deviation > flatness;

      if (splitsA && (!splitsB || (a.size >= b.size))) {
        for (final _BezierPiece half in a.halves) {
          pending.add((half, b));
        }
      } else if (splitsB) {
        for (final _BezierPiece half in b.halves) {
          pending.add((a, half));
        }
      } else {
        final BezierBezierIntersection? crossing = _bezierPiecesCrossing(
          curveA: curveA,
          curveB: curveB,
          pieceA: a,
          pieceB: b,
        );

        if ((crossing != null) &&
            _isInterior(crossing.tA, epsilon) &&
            _isInterior(crossing.tB, epsilon) &&
            !found.any(
              (BezierBezierIntersection other) =>
                  _isSameCrossing(crossing, other),
            )) {
          found.add(crossing);
          if (found.length > mpBezierBezierMaxCrossings) {
            return <BezierBezierIntersection>[];
          }
        }
      }
    }

    found.sort(
      (BezierBezierIntersection a, BezierBezierIntersection b) =>
          a.tA.compareTo(b.tA),
    );

    return found;
  }

  static bool _isInterior(double t, double epsilon) =>
      (t > epsilon) && (t < 1.0 - epsilon);

  static bool _isSameCrossing(
    BezierBezierIntersection a,
    BezierBezierIntersection b,
  ) =>
      ((a.tA - b.tA).abs() < mpBezierBezierDeduplicationEpsilon) &&
      ((a.tB - b.tB).abs() < mpBezierBezierDeduplicationEpsilon);

  /// The crossing of two almost straight pieces of two curves: that of their
  /// chords, moved to the curves with Newton's method.
  static BezierBezierIntersection? _bezierPiecesCrossing({
    required _BezierPiece curveA,
    required _BezierPiece curveB,
    required _BezierPiece pieceA,
    required _BezierPiece pieceB,
  }) {
    final Offset? chordParameters = _solveCrossing(
      directionA: pieceA.p3 - pieceA.p0,
      directionB: pieceB.p3 - pieceB.p0,
      startDifference: pieceB.p0 - pieceA.p0,
    );

    if ((chordParameters == null) ||
        !_isOnChord(chordParameters.dx) ||
        !_isOnChord(chordParameters.dy)) {
      return null;
    }

    double tA =
        pieceA.tMin + (chordParameters.dx * (pieceA.tMax - pieceA.tMin));
    double tB =
        pieceB.tMin + (chordParameters.dy * (pieceB.tMax - pieceB.tMin));

    for (int i = 0; i < mpBezierBezierNewtonIterations; i++) {
      final Offset? step = _solveCrossing(
        directionA: curveA.derivativeAt(tA),
        directionB: curveB.derivativeAt(tB),
        startDifference: curveB.pointAt(tB) - curveA.pointAt(tA),
      );

      if (step == null) {
        break;
      }
      tA += step.dx;
      tB += step.dy;
    }

    return (tA: tA, tB: tB, point: curveA.pointAt(tA));
  }

  static bool _isOnChord(double parameter) =>
      (parameter > -mpBezierBezierChordTolerance) &&
      (parameter < 1.0 + mpBezierBezierChordTolerance);

  /// The (a, b) for which `a·directionA - b·directionB = startDifference`, or
  /// null when the directions are parallel.
  static Offset? _solveCrossing({
    required Offset directionA,
    required Offset directionB,
    required Offset startDifference,
  }) {
    final double determinant =
        (directionA.dx * directionB.dy) - (directionA.dy * directionB.dx);

    if (determinant.abs() <=
        (directionA.distance *
            directionB.distance *
            mpBezierBezierParallelSine)) {
      return null;
    }

    return Offset(
      ((startDifference.dx * directionB.dy) -
              (startDifference.dy * directionB.dx)) /
          determinant,
      ((startDifference.dx * directionA.dy) -
              (startDifference.dy * directionA.dx)) /
          determinant,
    );
  }

  /// Twice the area between a cubic Bézier curve and the origin, positive when
  /// the curve goes from the x axis to the y axis. The sum over the curves of a
  /// closed line is twice its area.
  static double bezierDoubleAreaToOrigin(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
  ) {
    double cross(Offset a, Offset b) => (a.dx * b.dy) - (a.dy * b.dx);

    return ((6.0 * (cross(p0, p1) + cross(p2, p3))) +
            (3.0 * (cross(p0, p2) + cross(p1, p2) + cross(p1, p3))) +
            cross(p0, p3)) /
        10.0;
  }

  /// The point of a cubic Bézier curve at [t].
  static Offset bezierPoint(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double t,
  ) {
    final double oneMinusT = 1.0 - t;
    final double oneMinusT2 = oneMinusT * oneMinusT;
    final double t2 = t * t;

    return Offset(
      (oneMinusT2 * oneMinusT * p0.dx) +
          (3.0 * oneMinusT2 * t * p1.dx) +
          (3.0 * oneMinusT * t2 * p2.dx) +
          (t2 * t * p3.dx),
      (oneMinusT2 * oneMinusT * p0.dy) +
          (3.0 * oneMinusT2 * t * p1.dy) +
          (3.0 * oneMinusT * t2 * p2.dy) +
          (t2 * t * p3.dy),
    );
  }

  /// Solves cubic polynomial: a*t³ + b*t² + c*t + d = 0.
  /// Returns a list of real roots in range [0, 1]. Uses numerical sampling + Newton-Raphson.
  static List<double> _solveCubicPolynomial(
    double a,
    double b,
    double c,
    double d,
  ) {
    const double eps = 1e-14;

    // Polynomial and its derivative
    double poly(double t) => a * t * t * t + b * t * t + c * t + d;
    double polyDerivative(double t) => 3.0 * a * t * t + 2.0 * b * t + c;

    // Handle degenerate cases
    if (a.abs() < eps) {
      // Quadratic: b*t² + c*t + d = 0
      if (b.abs() < eps) {
        // Linear: c*t + d = 0
        if (c.abs() < eps) {
          return []; // No solution (constant non-zero)
        }
        final double root = -d / c;
        if ((root >= -eps) && (root <= 1.0 + eps)) {
          return [root];
        }
        return [];
      }

      final double discriminant = c * c - 4.0 * b * d;
      if (discriminant < -eps) {
        return []; // No real roots
      }

      final List<double> roots = [];
      if (discriminant.abs() < eps) {
        final double root = -c / (2.0 * b);
        if ((root >= -eps) && (root <= 1.0 + eps)) {
          roots.add(root);
        }
      } else {
        final double sqrtDisc = sqrt(discriminant);
        final double root1 = (-c + sqrtDisc) / (2.0 * b);
        final double root2 = (-c - sqrtDisc) / (2.0 * b);
        if ((root1 >= -eps) && (root1 <= 1.0 + eps)) {
          roots.add(root1);
        }
        if ((root2 >= -eps) && (root2 <= 1.0 + eps)) {
          roots.add(root2);
        }
      }
      return roots;
    }

    // For cubic: use sampling to bracket roots, then Newton-Raphson to refine
    final List<double> roots = [];
    const int samples = 100;

    for (int i = 0; i < samples; i++) {
      final double t1 = i / samples;
      final double t2 = (i + 1) / samples;
      final double v1 = poly(t1);
      final double v2 = poly(t2);

      // Check for sign change (bracket a root)
      if ((v1 * v2) < 0 || (v1.abs() < eps && i > 0)) {
        // Use Newton-Raphson to refine
        double tRoot = (t1 + t2) / 2.0;
        for (int iter = 0; iter < 20; iter++) {
          final double deriv = polyDerivative(tRoot);
          if (deriv.abs() < eps) {
            break; // Stuck at critical point
          }
          final double nextT = tRoot - poly(tRoot) / deriv;
          if ((nextT - tRoot).abs() < 1e-12) {
            break; // Converged
          }
          tRoot = nextT;
        }

        // Check if already added (avoid duplicates)
        bool isDuplicate = false;
        for (final double existingRoot in roots) {
          if ((tRoot - existingRoot).abs() < 1e-10) {
            isDuplicate = true;
            break;
          }
        }

        if (!isDuplicate && (tRoot >= -eps) && (tRoot <= 1.0 + eps)) {
          roots.add(tRoot);
        }
      }
    }

    roots.sort();
    return roots;
  }
}

/// The piece of a cubic Bézier curve between two values of its parameter.
class _BezierPiece {
  final Offset p0;
  final Offset p1;
  final Offset p2;
  final Offset p3;
  final double tMin;
  final double tMax;
  final double left;
  final double top;
  final double right;
  final double bottom;

  _BezierPiece(this.p0, this.p1, this.p2, this.p3, this.tMin, this.tMax)
    : left = min(min(p0.dx, p1.dx), min(p2.dx, p3.dx)),
      top = min(min(p0.dy, p1.dy), min(p2.dy, p3.dy)),
      right = max(max(p0.dx, p1.dx), max(p2.dx, p3.dx)),
      bottom = max(max(p0.dy, p1.dy), max(p2.dy, p3.dy));

  /// The longer side of the box around the control points.
  double get size => max(right - left, bottom - top);

  /// How far the control points are from where those of a straight line would
  /// be. The curve is never farther than that from its chord.
  late final double deviation = max(
    (p1 - Offset.lerp(p0, p3, 1 / 3)!).distance,
    (p2 - Offset.lerp(p0, p3, 2 / 3)!).distance,
  );

  late final List<_BezierPiece> halves = _halves();

  bool touches(_BezierPiece other) =>
      (left <= other.right) &&
      (right >= other.left) &&
      (top <= other.bottom) &&
      (bottom >= other.top);

  Offset pointAt(double t) => MPGeometryAux.bezierPoint(p0, p1, p2, p3, t);

  Offset derivativeAt(double t) {
    final double oneMinusT = 1.0 - t;

    return ((p1 - p0) * (3.0 * oneMinusT * oneMinusT)) +
        ((p2 - p1) * (6.0 * oneMinusT * t)) +
        ((p3 - p2) * (3.0 * t * t));
  }

  List<_BezierPiece> _halves() {
    final double tMiddle = (tMin + tMax) / 2.0;
    final Offset m01 = Offset.lerp(p0, p1, 0.5)!;
    final Offset m12 = Offset.lerp(p1, p2, 0.5)!;
    final Offset m23 = Offset.lerp(p2, p3, 0.5)!;
    final Offset m012 = Offset.lerp(m01, m12, 0.5)!;
    final Offset m123 = Offset.lerp(m12, m23, 0.5)!;
    final Offset middle = Offset.lerp(m012, m123, 0.5)!;

    return <_BezierPiece>[
      _BezierPiece(p0, m01, m012, middle, tMin, tMiddle),
      _BezierPiece(middle, m123, m23, p3, tMiddle, tMax),
    ];
  }
}
