// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';

/// Levels the lines with `-adjust horizontal` or `-adjust vertical` line
/// points once the scraps are joined: Therion's
/// `thdb2d::pp_process_adjustments`.
class MPScrapAdjustmentsAux {
  const MPScrapAdjustmentsAux._();

  /// Where the points to level of the lines of [sketch] are, as [place] says
  /// from where they are drawn, and where they should be.
  static List<MPPointPair> of(
    MPScrapSketch sketch,
    Offset Function(Offset point) place,
  ) {
    final List<MPPointPair> pairs = <MPPointPair>[];

    for (final MPSketchLine line in sketch.lines.values) {
      if ((line.points.length < 2) || line.adjusts.nonNulls.isEmpty) {
        continue;
      }

      final List<Offset> places = line.points.map(place).toList();

      for (final THOptionChoicesAdjustType adjust
          in THOptionChoicesAdjustType.values) {
        pairs.addAll(_pairsOf(line, places, adjust));
      }
    }

    return pairs;
  }

  static List<MPPointPair> _pairsOf(
    MPSketchLine line,
    List<Offset> places,
    THOptionChoicesAdjustType adjust,
  ) {
    if (!line.adjusts.contains(adjust)) {
      return const <MPPointPair>[];
    }

    final int firstFixed = line.adjusts.indexWhere(
      (THOptionChoicesAdjustType? other) => other != adjust,
    );

    /// All of them go to their average.
    if (firstFixed < 0) {
      final Offset average =
          places.reduce((Offset a, Offset b) => a + b) /
          places.length.toDouble();

      return <MPPointPair>[
        for (final Offset place in places)
          (from: place, to: _leveled(place, average, adjust)),
      ];
    }

    /// Each one goes to the last one before it that doesn't move, or to the
    /// first one that doesn't when there is none before.
    final List<MPPointPair> pairs = <MPPointPair>[];
    Offset fixed = places[firstFixed];
    bool isFixedAdded = false;

    for (final (int index, Offset place) in places.indexed) {
      if (line.adjusts[index] != adjust) {
        fixed = place;
        isFixedAdded = false;

        continue;
      }

      if (!isFixedAdded) {
        pairs.add((from: fixed, to: fixed));
        isFixedAdded = true;
      }

      pairs.add((from: place, to: _leveled(place, fixed, adjust)));
    }

    return pairs;
  }

  static Offset _leveled(
    Offset place,
    Offset reference,
    THOptionChoicesAdjustType adjust,
  ) => (adjust == THOptionChoicesAdjustType.horizontal)
      ? Offset(place.dx, reference.dy)
      : Offset(reference.dx, place.dy);
}
