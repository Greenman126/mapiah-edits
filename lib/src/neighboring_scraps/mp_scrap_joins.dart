// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_openings.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';

/// An item of a `join` line: a whole scrap when [elementMPID] is null, or
/// else one of its points or lines, with the line point it says, if any.
typedef MPJoinItem = ({MPScrapKey scrap, int? elementMPID, String? mark});

/// A `join` line of the project.
class MPProjectJoin {
  final List<MPJoinItem> items;

  /// How many openings of two scraps it joins.
  final int count;

  const MPProjectJoin({required this.items, this.count = 1});
}

/// Finds which points of the scraps are joined, those that will be a single
/// one on the map: Therion's `thdb2d::pp_process_joins`.
class MPScrapJoins {
  /// The lines Therion doesn't join by itself when their ends are the same.
  static const Set<THLineType> _notJoinedTypes = <THLineType>{
    THLineType.arrow,
    THLineType.gradient,
    THLineType.label,
    THLineType.section,
    THLineType.survey,
  };

  final MPScrapSketch? Function(MPScrapKey key) sketchOf;

  /// Where a point is on the map before the joins, to find the nearest ones.
  final Offset Function(MPScrapKey scrap, Offset point) placeOf;

  final Set<MPJoinPoint> _joined = <MPJoinPoint>{};

  final List<List<MPJoinPoint>> _groups = <List<MPJoinPoint>>[];

  /// [joins] go first and then the lines of [sketches] that end at the same
  /// point of the same file.
  MPScrapJoins({
    required List<MPProjectJoin> joins,
    required Iterable<MPScrapSketch> sketches,
    required this.sketchOf,
    required this.placeOf,
  }) {
    joins.forEach(_addJoin);
    _addSameEnds(sketches);
  }

  /// The points that are joined to one another, each one in a single group.
  List<List<MPJoinPoint>> get groups => _groups;

  /// Where [point] is in the drawing of its scrap.
  Offset? drawnPlaceOf(MPJoinPoint point) {
    final MPScrapSketch? sketch = sketchOf(point.scrap);
    final MPSketchLine? line = sketch?.lines[point.mpID];

    return (line == null)
        ? sketch?.pointPlaceOf(point.mpID)
        : line.points[point.index];
  }

  Offset _mapPlaceOf(MPJoinPoint point) =>
      placeOf(point.scrap, drawnPlaceOf(point)!);

  /// Joins [points]. When one of them was already joined, the others aren't
  /// moved to it nor joined again later: Therion does so too, although it
  /// seems to mean to join them all.
  void _addGroup(List<MPJoinPoint> points) {
    final bool isAnyJoined = points.any(_joined.contains);

    _joined.addAll(points);

    if (!isAnyJoined) {
      _groups.add(points.toSet().toList());
    }
  }

  void _addJoin(MPProjectJoin join) {
    if (join.items.length < 2) {
      return;
    }

    if (join.items.every((MPJoinItem item) => item.elementMPID == null)) {
      _addScrapsJoin(join);
    } else {
      _addPointsJoin(join.items);
    }
  }

  /// The point an item says; null when it says only the line.
  MPJoinPoint? _pointOf(MPJoinItem item) {
    final MPScrapSketch sketch = sketchOf(item.scrap)!;
    final MPSketchLine? line = sketch.lines[item.elementMPID];
    final int? index = (line == null)
        ? 0
        : ((item.mark == null) ? null : line.indexOfMark(item.mark!));

    return (index == null)
        ? null
        : (scrap: item.scrap, mpID: item.elementMPID!, index: index);
  }

  List<MPJoinPoint> _endsOf(MPJoinItem item) {
    final MPSketchLine line = sketchOf(item.scrap)!.lines[item.elementMPID]!;

    return <MPJoinPoint>[
      (scrap: item.scrap, mpID: line.mpID, index: 0),
      (scrap: item.scrap, mpID: line.mpID, index: line.points.length - 1),
    ];
  }

  void _addPointsJoin(List<MPJoinItem> items) {
    final List<MPJoinItem> known = items.where((MPJoinItem item) {
      final MPScrapSketch? sketch = sketchOf(item.scrap);
      final int? mpID = item.elementMPID;

      return (sketch != null) &&
          (mpID != null) &&
          (sketch.lines.containsKey(mpID) ||
              (sketch.pointPlaceOf(mpID) != null));
    }).toList();

    if (known.length < 2) {
      return;
    }

    final List<MPJoinPoint?> points = known.map(_pointOf).toList();
    final MPJoinPoint reference =
        points.nonNulls.firstOrNull ??
        _nearest(_endsOf(known[0]), _endsOf(known[1])).$1;
    final Offset referencePlace = _mapPlaceOf(reference);

    _addGroup(<MPJoinPoint>[
      for (final (int index, MPJoinPoint? point) in points.indexed)
        point ??
            _endsOf(known[index]).reduce(
              (MPJoinPoint a, MPJoinPoint b) =>
                  ((_mapPlaceOf(a) - referencePlace).distance <
                      (_mapPlaceOf(b) - referencePlace).distance)
                  ? a
                  : b,
            ),
    ]);
  }

  /// The nearest pair of a point of [first] and one of [second].
  (MPJoinPoint, MPJoinPoint) _nearest(
    List<MPJoinPoint> first,
    List<MPJoinPoint> second,
  ) {
    (MPJoinPoint, MPJoinPoint) nearest = (first.first, second.first);
    double nearestDistance = double.infinity;

    for (final MPJoinPoint b in second) {
      for (final MPJoinPoint a in first) {
        final double distance = (_mapPlaceOf(a) - _mapPlaceOf(b)).distance;

        if (distance < nearestDistance) {
          nearest = (a, b);
          nearestDistance = distance;
        }
      }
    }

    return nearest;
  }

  /// Joins the openings of two scraps that are the nearest to each other.
  void _addScrapsJoin(MPProjectJoin join) {
    final MPScrapSketch? first = sketchOf(join.items[0].scrap);
    final MPScrapSketch? second = sketchOf(join.items[1].scrap);

    if ((first == null) || (second == null)) {
      return;
    }

    final List<MPScrapOpening> firstOpenings = MPScrapOpeningsAux.of(first);
    final List<MPScrapOpening> secondOpenings = MPScrapOpeningsAux.of(second);
    final int count = math.min(
      join.count,
      math.min(firstOpenings.length, secondOpenings.length),
    );

    for (int index = 0; index < count; index++) {
      final (MPScrapOpening a, MPScrapOpening b) = _nearestOpenings(
        firstOpenings,
        secondOpenings,
      );

      firstOpenings.remove(a);
      secondOpenings.remove(b);

      final Offset aSide = _mapPlaceOf(a.start) - _mapPlaceOf(a.end);
      final Offset bSide = _mapPlaceOf(b.start) - _mapPlaceOf(b.end);
      final bool isSameWay =
          ((aSide.dx * bSide.dx) + (aSide.dy * bSide.dy)) >= 0;

      /// Therion puts them right after the line, the last ones first.
      _addGroup(<MPJoinPoint>[a.start, isSameWay ? b.start : b.end]);
      _addGroup(<MPJoinPoint>[a.end, isSameWay ? b.end : b.start]);
    }
  }

  Offset _middleOf(MPScrapOpening opening) =>
      (_mapPlaceOf(opening.start) + _mapPlaceOf(opening.end)) / 2;

  (MPScrapOpening, MPScrapOpening) _nearestOpenings(
    List<MPScrapOpening> first,
    List<MPScrapOpening> second,
  ) {
    (MPScrapOpening, MPScrapOpening) nearest = (first.first, second.first);
    double nearestDistance = double.infinity;

    for (final MPScrapOpening a in first) {
      for (final MPScrapOpening b in second) {
        final double distance = (_middleOf(a) - _middleOf(b)).distance;

        if (distance < nearestDistance) {
          nearest = (a, b);
          nearestDistance = distance;
        }
      }
    }

    return nearest;
  }

  /// Joins the lines of different scraps of a file that end at the same
  /// point of it, as Therion does by itself.
  void _addSameEnds(Iterable<MPScrapSketch> sketches) {
    final Map<(String, Offset), List<MPJoinPoint>> endsByPlace =
        <(String, Offset), List<MPJoinPoint>>{};

    for (final MPScrapSketch sketch in sketches) {
      for (final MPSketchLine line in sketch.lines.values) {
        if (_notJoinedTypes.contains(line.type)) {
          continue;
        }

        for (final int index in <int>{0, line.points.length - 1}) {
          endsByPlace
              .putIfAbsent((
                sketch.key.filePath,
                line.points[index],
              ), () => <MPJoinPoint>[])
              .add((scrap: sketch.key, mpID: line.mpID, index: index));
        }
      }
    }

    for (final List<MPJoinPoint> ends in endsByPlace.values) {
      for (final (int index, MPJoinPoint end) in ends.indexed) {
        for (final MPJoinPoint other in ends.skip(index + 1)) {
          if (other.scrap != end.scrap) {
            _addGroup(<MPJoinPoint>[end, other]);
          }
        }
      }
    }
  }
}
