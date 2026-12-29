// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
// Adapter: a source curve made of consecutive cubic Beziers
import 'dart:collection';
import 'dart:math' as math;

import 'package:mapiah/src/auxiliary/mp_bezier_fit_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';

/// How to use the example
/// Build a list of connected cubics and call:
/// final result = simplifyCubicChain(myCubics, accuracy: 0.5);
/// Or, if you prefer the near-optimal approach, swap the call inside the function to fitToBezPathOpt.
class MPCubicChainSource extends MPParamCurveFit {
  final List<MPCubicBez> curves;
  final List<(double, double, double)?> _segmentMoments;
  final List<double?> _segmentLengths;

  MPCubicChainSource(this.curves)
    : _segmentMoments = List<(double, double, double)?>.filled(
        curves.length,
        null,
      ),
      _segmentLengths = List<double?>.filled(curves.length, null) {
    if (curves.isEmpty) {
      throw ArgumentError('curves must not be empty');
    }
  }

  int get _n => curves.length;

  // Map global t∈[0,1] to segment index and local u∈[0,1]
  (int, double) _segForT(double t) {
    final double tt = t.clamp(0.0, 1.0);

    int i = (tt * _n).floor();
    if (i >= _n) {
      i = _n - 1;
    }

    final double u = tt * _n - i;

    return (i, u);
  }

  @override
  (MPFitPoint, MPVec2) samplePtDeriv(double t) {
    final (int i, double u) = _segForT(t);
    final MPCubicBez c = curves[i];
    final MPFitPoint p = c.eval(u);
    // Chain rule: dt over concatenated segments (equal share per segment)
    final MPVec2 d = c.deriv(u) * _n.toDouble();

    return (p, d);
  }

  @override
  MPCurveFitSample samplePtTangent(double t, double sign) {
    var (int segment, double u) = _segForT(t);

    /// At a join, the direction of the curve is that of the side asked for: a
    /// span ends with the direction of its own last segment, not with that of
    /// the segment after it.
    if ((sign < 0) && (segment > 0) && (u <= mpBezierFitJoinTolerance)) {
      segment--;
      u = 1;
    } else if ((sign >= 0) &&
        (segment < _n - 1) &&
        (u >= 1 - mpBezierFitJoinTolerance)) {
      segment++;
      u = 0;
    }

    final MPFitPoint p = curves[segment].eval(u);

    MPVec2 d = curves[segment].deriv(u) * _n.toDouble();

    // If near a cusp or join, peek slightly to the chosen side
    if (d.x * d.x + d.y * d.y < 1e-18) {
      final double eps = (sign >= 0 ? 1 : -1) * (1e-5 / _n);
      final double tp = (t + eps).clamp(0.0, 1.0);

      d = samplePtDeriv(tp).$2;
    }

    return MPCurveFitSample(p, d);
  }

  @override
  double? breakCusp(MPFitRange range) {
    // Always break only at actual cusps (sharp direction change), not at every join.
    for (int i = 1; i < _n; i++) {
      final double b = i / _n;

      if (b <= range.start || b >= range.end) {
        continue;
      }
      if (_isCuspAtJoin(i)) {
        return b;
      }
    }

    return null;
  }

  // Heuristic cusp detector at the join between curves[i-1] and curves[i].
  // Returns true when the tangent direction changes acutely (angle > threshold).
  bool _isCuspAtJoin(int i) {
    final MPCubicBez prev = curves[i - 1];
    final MPCubicBez next = curves[i];

    // Tangents at the boundary
    MPVec2 t1 = prev.deriv(1.0);
    MPVec2 t2 = next.deriv(0.0);

    const double eps = 1e-12;
    // If derivative nearly zero at the junction (rare), peek slightly inside
    if (t1.hypot() < eps) {
      t1 = prev.deriv(1.0 - 1e-5);
    }
    if (t2.hypot() < eps) {
      t2 = next.deriv(1e-5);
    }

    final double n1 = t1.hypot();
    final double n2 = t2.hypot();

    if ((n1 < eps) || (n2 < eps)) {
      return false; // can't classify, assume no cusp
    }

    final double dot = (t1.dot(t2)) / (n1 * n2);
    final double clamped = dot.clamp(-1.0, 1.0);
    final double angle = math.acos(clamped);

    // Threshold: treat as cusp when turn exceeds 60 degrees.
    const double cuspAngleThreshold = mp60DegreesInRad;

    return angle > cuspAngleThreshold;
  }

  @override
  int extraSampleCount(MPFitRange range) {
    final int segmentCount = ((range.end - range.start) * _n).round();

    return ((segmentCount * mpBezierFitSamplesPerMergedSegment) > nSample)
        ? (segmentCount * mpBezierFitSamplesPerMergedSegment)
        : 0;
  }

  /// Only the whole segments of [range] count: merges start and end at joins.
  @override
  double? arcLength(MPFitRange range) {
    final int from = (range.start * _n).round();
    final int to = (range.end * _n).round();

    double length = 0;

    for (int i = from; i < to; i++) {
      length += _segmentLengths[i] ??= curves[i].arclen(0);
    }

    return length;
  }

  /// The area and first moments below the span: the sum of those of its
  /// segments. Each one is a polynomial that the quadrature integrates
  /// exactly, while a single quadrature over many segments would miss what
  /// happens between its 16 points.
  @override
  (double, double, double) momentIntegrals(MPFitRange range) {
    double area = 0;
    double momentX = 0;
    double momentY = 0;
    double from = range.start * _n;
    final double to = range.end * _n;

    while (from < to) {
      final int segment = math.min(
        (from + mpBezierFitJoinTolerance).floor(),
        _n - 1,
      );
      final double next = math.min(to, segment + 1.0);

      if (((next - from) > (1 - mpBezierFitJoinTolerance))) {
        final (double a, double x, double y) = _segmentMoments[segment] ??=
            _momentsOf(curves[segment], 0, 1);

        area += a;
        momentX += x;
        momentY += y;
      } else {
        final (double a, double x, double y) = _momentsOf(
          curves[segment],
          from - segment,
          next - segment,
        );

        area += a;
        momentX += x;
        momentY += y;
      }
      from = (segment + 1.0) >= to ? to : (segment + 1.0);
    }

    return (area, momentX, momentY);
  }

  static (double, double, double) _momentsOf(
    MPCubicBez curve,
    double from,
    double to,
  ) {
    final double middle = 0.5 * (from + to);
    final double halfLength = 0.5 * (to - from);

    double area = 0;
    double momentX = 0;
    double momentY = 0;

    for (final (double weight, double node) in mpGaussLegendre16) {
      final double u = middle + (node * halfLength);
      final MPFitPoint p = curve.eval(u);
      final double areaPart = weight * curve.deriv(u).x * p.y;

      area += areaPart;
      momentX += p.x * areaPart;
      momentY += p.y * areaPart;
    }

    return (area * halfLength, momentX * halfLength, momentY * halfLength);
  }
}

List<MPCubicBez> mpSimplifyCubicChain(
  List<MPCubicBez> chain, {
  double accuracy = mpLineSimplifyEpsilonOnScreen,
}) {
  // Merge-only simplification: never split original segments; only merge
  // consecutive segments when a single cubic fits the span within accuracy.
  // This guarantees the output segment count is <= input.
  if (chain.length <= 1) {
    return List<MPCubicBez>.from(chain);
  }

  final MPCubicChainSource source = MPCubicChainSource(chain);
  final List<int> hardEnds = _hardEnds(source);
  final List<MPCubicBez> out = <MPCubicBez>[];

  int from = 0;

  while (from < chain.length) {
    final (MPCubicBez merged, int to) = _longestMerge(
      source: source,
      from: from,
      hardEnd: hardEnds[from],
      accuracy: accuracy,
    );

    out.add(merged);
    from = to;
  }

  return out;
}

/// For each segment, the end of the longest span that can start with it: the
/// next cusp, which no merge may cross, or the end of the chain.
List<int> _hardEnds(MPCubicChainSource source) {
  final int count = source.curves.length;
  final List<int> hardEnds = List<int>.filled(count, count);

  int hardEnd = count;

  for (int i = count - 1; i >= 0; i--) {
    hardEnds[i] = hardEnd;

    if ((i > 0) && source._isCuspAtJoin(i)) {
      hardEnd = i;
    }
  }

  return hardEnds;
}

/// The longest span of segments from [from] that a single cubic fits within
/// [accuracy], as the cubic and the index of the first segment after it: the
/// segment [from] itself, unchanged, when it can't be merged with the next.
///
/// The span doubles until it doesn't fit, and a binary search between the
/// last two lengths finds where it stops fitting. A span longer than one that
/// doesn't fit may still do, so the search goes on until
/// [mpLineSimplifyLookAheadSegments] lengths in a row don't fit. It finds the
/// same merges as trying every length from the longest one, with a number of
/// fits that doesn't grow with the length of the line.
(MPCubicBez, int) _longestMerge({
  required MPCubicChainSource source,
  required int from,
  required int hardEnd,
  required double accuracy,
}) {
  final List<MPCubicBez> chain = source.curves;

  MPCubicBez merged = chain[from];
  int fitting = from + 1;

  bool fits(int to) {
    final (MPCubicBez, double)? fit = mpFitToCubic(
      source,
      MPFitRange(from / chain.length, to / chain.length),
      accuracy,
    );

    if (fit == null) {
      return false;
    }

    merged = fit.$1.copyWith(lineSegment: chain[to - 1].lineSegment);
    fitting = to;

    return true;
  }

  int notFitting = hardEnd + 1;

  for (int length = 2; fitting < hardEnd; length *= 2) {
    final int to = math.min(from + length, hardEnd);

    if (!fits(to)) {
      notFitting = to;

      break;
    }
  }

  while (notFitting - fitting > 1) {
    final int middle = (fitting + notFitting) ~/ 2;

    if (!fits(middle)) {
      notFitting = middle;
    }
  }

  int misses = 0;

  for (
    int to = fitting + 1;
    (to <= hardEnd) && (misses < mpLineSimplifyLookAheadSegments);
    to++
  ) {
    misses = fits(to) ? 0 : (misses + 1);
  }

  return (merged, fitting);
}

// Note: cusp detection is implemented once in CubicChainSource._isCuspAtJoin.

List<THLineSegment> mpSimplifyTHBezierLineSegments(
  List<THLineSegment> originalLineSegmentsList, {
  double accuracy = mpLineSimplifyEpsilonOnScreen,
  required int decimalPositions,
}) {
  final List<MPCubicBez> asCubicBez = mpConvertTHBeziersToCubicBez(
    originalLineSegmentsList,
  );
  final List<MPCubicBez> fittedCubics = mpSimplifyCubicChain(
    asCubicBez,
    accuracy: accuracy,
  );

  // print("Original segments: ${originalLineSegmentsList.length}");
  // print("asCubicBez segments: ${asCubicBez.length}");
  // print("Fitted cubics: ${fittedCubics.length}");

  // Invariant: merge-only simplifier guarantees non-increase.
  assert(
    fittedCubics.length <= asCubicBez.length,
    'Simplifier must not increase segment count',
  );
  if (fittedCubics.length == asCubicBez.length) {
    // No effective simplification; keep original for stability.
    return originalLineSegmentsList;
  }

  if (fittedCubics.isEmpty) {
    throw Exception(
      'Error: fittedCubics.isEmpty at TH2FileEditElementEditController.simplifySelectedLines(). Length: ${fittedCubics.length}',
    );
  }

  final List<THLineSegment> simplifiedLineSegmentsList =
      mpConvertCubicBezToTHBezierLineSegments(
        cubicBezs: fittedCubics,
        originalLineSegmentsList: originalLineSegmentsList,
        decimalPositionsForCalculatedValues: decimalPositions,
      );

  return simplifiedLineSegmentsList;
}

List<THLineSegment> mpConvertCubicBezToTHBezierLineSegments({
  required List<MPCubicBez> cubicBezs,
  required List<THLineSegment> originalLineSegmentsList,
  required int decimalPositionsForCalculatedValues,
}) {
  final List<THLineSegment> lineSegmentsList = [];
  final THLineSegment firstOriginalLineSegment = originalLineSegmentsList.first;
  final int parentMPID = firstOriginalLineSegment.parentMPID;
  final THStraightLineSegment firstFittedLineSegment =
      firstOriginalLineSegment is THStraightLineSegment
      ? firstOriginalLineSegment
      : THStraightLineSegment(
          parentMPID: parentMPID,
          endPoint: firstOriginalLineSegment.endPoint,
          optionsMap: firstOriginalLineSegment.optionsMap,
          attrOptionsMap: firstOriginalLineSegment.attrOptionsMap,
        );

  lineSegmentsList.add(firstFittedLineSegment);

  for (final MPCubicBez fittedCubic in cubicBezs) {
    final THPositionPart controlPoint1;
    final THPositionPart controlPoint2;
    final THPositionPart endPoint;
    final SplayTreeMap<THCommandOptionType, THCommandOption>? optionsMap;
    final SplayTreeMap<String, THAttrCommandOption>? attrOptionsMap;

    if (fittedCubic.isCalculated ||
        (fittedCubic.p1.lineSegment == null) ||
        (fittedCubic.p1.lineSegment! is! THBezierCurveLineSegment)) {
      controlPoint1 = THPositionPart(
        coordinates: fittedCubic.p1.toOffset(),
        decimalPositions: decimalPositionsForCalculatedValues,
      );
    } else {
      final THBezierCurveLineSegment originalLineSegment =
          fittedCubic.p1.lineSegment! as THBezierCurveLineSegment;

      controlPoint1 = originalLineSegment.controlPoint1;
    }

    if (fittedCubic.isCalculated ||
        (fittedCubic.p2.lineSegment == null) ||
        (fittedCubic.p2.lineSegment! is! THBezierCurveLineSegment)) {
      controlPoint2 = THPositionPart(
        coordinates: fittedCubic.p2.toOffset(),
        decimalPositions: decimalPositionsForCalculatedValues,
      );
    } else {
      final THBezierCurveLineSegment originalLineSegment =
          fittedCubic.p2.lineSegment! as THBezierCurveLineSegment;

      controlPoint2 = originalLineSegment.controlPoint2;
    }

    if (fittedCubic.lineSegment == null) {
      endPoint = THPositionPart(
        coordinates: fittedCubic.p3.toOffset(),
        decimalPositions: decimalPositionsForCalculatedValues,
      );
      optionsMap = null;
      attrOptionsMap = null;
    } else {
      final THLineSegment originalLineSegment = fittedCubic.lineSegment!;

      endPoint = originalLineSegment.endPoint;
      optionsMap = originalLineSegment.optionsMap;
      attrOptionsMap = originalLineSegment.attrOptionsMap;
    }

    final THBezierCurveLineSegment fittedLineSegment = THBezierCurveLineSegment(
      parentMPID: parentMPID,
      controlPoint1: controlPoint1,
      controlPoint2: controlPoint2,
      endPoint: endPoint,
      optionsMap: optionsMap,
      attrOptionsMap: attrOptionsMap,
    );

    lineSegmentsList.add(fittedLineSegment);
  }

  return lineSegmentsList;
}
