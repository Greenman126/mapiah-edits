// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

/// A pair of places that should be the same one: [from] is moved to [to].
typedef MPPointPair = ({Offset from, Offset to});

/// A move of the plane that keeps the shapes: it turns, scales and shifts
/// them, and may mirror them first (y to -y).
class MPPlaneSimilarity {
  static const MPPlaneSimilarity identity = MPPlaneSimilarity(a: 1, b: 0);

  /// The scale times the cosine and the sine of the turn.
  final double a;

  final double b;

  final Offset shift;

  final bool isMirrored;

  const MPPlaneSimilarity({
    required this.a,
    required this.b,
    this.shift = Offset.zero,
    this.isMirrored = false,
  });

  MPPlaneSimilarity.translation(Offset shift) : this(a: 1, b: 0, shift: shift);

  /// The one that moves [from1] to [to1] and [from2] to [to2].
  factory MPPlaneSimilarity.fromTwoPoints({
    required Offset from1,
    required Offset from2,
    required Offset to1,
    required Offset to2,
  }) {
    final Offset from = from2 - from1;
    final Offset to = to2 - to1;
    final double square = from.distanceSquared;
    final double a = ((to.dx * from.dx) + (to.dy * from.dy)) / square;
    final double b = ((to.dy * from.dx) - (to.dx * from.dy)) / square;
    final MPPlaneSimilarity turn = MPPlaneSimilarity(a: a, b: b);

    return turn.shifted(to1 - turn.apply(from1));
  }

  /// The one that best moves the first place of each pair to the second one,
  /// by least squares, as Therion's `thdb2d::pp_adjust_points`. With a single
  /// place, or all of them in the same one, it only shifts.
  factory MPPlaneSimilarity.fitting(List<MPPointPair> pairs) {
    if (pairs.isEmpty) {
      return identity;
    }

    Offset fromMean = Offset.zero;
    Offset toMean = Offset.zero;

    for (final MPPointPair pair in pairs) {
      fromMean += pair.from;
      toMean += pair.to;
    }

    fromMean /= pairs.length.toDouble();
    toMean /= pairs.length.toDouble();

    double square = 0;
    double along = 0;
    double across = 0;

    for (final MPPointPair pair in pairs) {
      final Offset from = pair.from - fromMean;
      final Offset to = pair.to - toMean;

      square += from.distanceSquared;
      along += (to.dx * from.dx) + (to.dy * from.dy);
      across += (to.dy * from.dx) - (to.dx * from.dy);
    }

    if ((square == 0) || ((along == 0) && (across == 0))) {
      return MPPlaneSimilarity.translation(pairs.first.to - pairs.first.from);
    }

    final MPPlaneSimilarity turn = MPPlaneSimilarity(
      a: along / square,
      b: across / square,
    );

    return turn.shifted(toMean - turn.apply(fromMean));
  }

  double get scale => math.sqrt((a * a) + (b * b));

  Offset apply(Offset point) {
    final double y = isMirrored ? -point.dy : point.dy;

    return Offset(
      (a * point.dx) - (b * y) + shift.dx,
      (b * point.dx) + (a * y) + shift.dy,
    );
  }

  MPPlaneSimilarity shifted(Offset offset) => MPPlaneSimilarity(
    a: a,
    b: b,
    shift: shift + offset,
    isMirrored: isMirrored,
  );

  /// This one and then [next].
  MPPlaneSimilarity then(MPPlaneSimilarity next) {
    final double turnedB = next.isMirrored ? -b : b;

    return MPPlaneSimilarity(
      a: (next.a * a) - (next.b * turnedB),
      b: (next.b * a) + (next.a * turnedB),
      shift: next.apply(shift),
      isMirrored: isMirrored != next.isMirrored,
    );
  }

  MPPlaneSimilarity get inverse {
    final double square = (a * a) + (b * b);
    final MPPlaneSimilarity turn = MPPlaneSimilarity(
      a: a / square,
      b: (isMirrored ? b : -b) / square,
      isMirrored: isMirrored,
    );

    return turn.shifted(-turn.apply(shift));
  }
}
