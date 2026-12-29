// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';

/// Moves the points near some places the more the nearer they are to them, so
/// that each place ends exactly where it should: how Therion joins the scraps
/// (`thdb2d::pp_shift_points`).
class MPPointsShift {
  final List<MPPointPair> pairs;

  const MPPointsShift(this.pairs);

  Offset apply(Offset point) {
    Offset sum = Offset.zero;
    double weights = 0;

    for (final MPPointPair pair in pairs) {
      final double square = (point - pair.from).distanceSquared;

      if (square == 0) {
        return pair.to;
      }

      sum += (pair.to - pair.from) / square;
      weights += 1 / square;
    }

    return (weights == 0) ? point : (point + (sum / weights));
  }
}

/// A shot of the survey, or a station with no shot, in a scrap: where it is
/// drawn and where it should be.
class _BendFeature {
  final Offset from;

  final Offset to;

  final MPPlaneSimilarity move;

  _BendFeature.station(MPPointPair station)
    : from = station.from,
      to = station.from,
      move = MPPlaneSimilarity.translation(station.to - station.from);

  _BendFeature.shot(MPPointPair start, MPPointPair end)
    : from = start.from,
      to = end.from,
      move = MPPlaneSimilarity.fromTwoPoints(
        from1: start.from,
        from2: end.from,
        to1: start.to,
        to2: end.to,
      );

  double squareDistanceTo(Offset point) {
    final Offset vector = to - from;
    final double square = vector.distanceSquared;
    final Offset start = point - from;

    if (square == 0) {
      return start.distanceSquared;
    }

    final double part =
        ((start.dx * vector.dx) + (start.dy * vector.dy)) / square;

    return (point - from - (vector * math.max(0, math.min(1, part))))
        .distanceSquared;
  }
}

/// Bends a scrap so that its stations are where the survey says: Therion's
/// `thmorph2trans`. Each shot between two stations of the scrap moves,
/// turns and scales what is around it.
class MPScrapBend {
  final List<_BendFeature> _features = <_BendFeature>[];

  /// The stations are given by [stations], which are where they are drawn
  /// and where they should be, and [shots] are the pairs of them that a shot
  /// joins, as places in that list.
  MPScrapBend({
    required List<MPPointPair> stations,
    required List<(int, int)> shots,
  }) {
    final Set<int> used = <int>{};

    void addShot(int start, int end) {
      _features.add(_BendFeature.shot(stations[start], stations[end]));
      used
        ..add(start)
        ..add(end);
    }

    for (final (int start, int end) in shots) {
      if (_areApart(stations[start], stations[end])) {
        addShot(start, end);
      }
    }

    for (int index = 0; index < stations.length; index++) {
      if (used.contains(index)) {
        continue;
      }

      final int? nearest = _nearestTo(index, stations);

      if (nearest == null) {
        _features.add(_BendFeature.station(stations[index]));
      } else {
        addShot(index, nearest);
      }
    }
  }

  static bool _areApart(MPPointPair a, MPPointPair b) =>
      (a.from != b.from) && (a.to != b.to);

  static int? _nearestTo(int index, List<MPPointPair> stations) {
    int? nearest;
    double nearestSquare = double.infinity;

    for (int other = 0; other < stations.length; other++) {
      if ((other == index) || !_areApart(stations[index], stations[other])) {
        continue;
      }

      final double square =
          (stations[index].to - stations[other].to).distanceSquared;

      if (square < nearestSquare) {
        nearest = other;
        nearestSquare = square;
      }
    }

    return nearest;
  }

  Offset apply(Offset point) {
    Offset sum = Offset.zero;
    double weights = 0;

    for (final _BendFeature feature in _features) {
      final double square = feature.squareDistanceTo(point);

      if (square == 0) {
        return feature.move.apply(point);
      }

      final double weight = 1 / (square * square);

      sum += feature.move.apply(point) * weight;
      weights += weight;
    }

    return (weights == 0) ? point : (sum / weights);
  }
}
