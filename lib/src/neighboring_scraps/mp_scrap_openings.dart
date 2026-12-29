// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';

/// Where the outline of a scrap has no wall, as where a passage goes on into
/// the next scrap: the wall points on both sides.
typedef MPScrapOpening = ({MPJoinPoint start, MPJoinPoint end});

/// A line of the outline, as it is followed.
class _OutlineStep {
  final MPSketchLine line;

  final bool isBackwards;

  const _OutlineStep(this.line, {required this.isBackwards});

  int get length => line.points.length;

  int indexAt(int position) => isBackwards ? (length - 1 - position) : position;

  Offset pointAt(int position) => line.points[indexAt(position)];

  /// Whether there is a wall from the point at [position] to the next one.
  bool isWallAfter(int position) =>
      line.isWallPart[isBackwards ? (length - 2 - position) : position];

  bool get startsWithWall => (length < 2) || isWallAfter(0);
}

/// Finds the openings of a scrap, which `join` uses to join two scraps by
/// their names, as Therion's `thscrap::get_outline` and `thscrap::get_ends`.
class MPScrapOpeningsAux {
  const MPScrapOpeningsAux._();

  /// The openings of [sketch], in the order Therion tries them: the last one
  /// found first.
  static List<MPScrapOpening> of(MPScrapSketch sketch) => <MPScrapOpening>[
    for (final List<_OutlineStep> outline in _outlinesOf(sketch))
      ..._openingsOf(outline, sketch.key),
  ].reversed.toList();

  /// The outlines of the scrap: the outer one and those of its pillars, each
  /// one as the lines that follow one another.
  static List<List<_OutlineStep>> _outlinesOf(MPScrapSketch sketch) {
    final List<MPSketchLine> left = _sortedOutlineLines(sketch);
    final List<List<_OutlineStep>> outlines = <List<_OutlineStep>>[];

    while (left.isNotEmpty) {
      final MPSketchLine first = left.removeAt(0);
      final List<_OutlineStep> outline = <_OutlineStep>[
        _OutlineStep(first, isBackwards: false),
      ];

      while (!first.isClosed) {
        final _OutlineStep last = outline.last;
        final _OutlineStep? next = _nextStep(
          end: last.pointAt(last.length - 1),
          start: first.points.first,
          candidates: left.where(
            (MPSketchLine line) => line.outline == first.outline,
          ),
        );

        if (next == null) {
          break;
        }

        left.remove(next.line);
        outline.add(next);
      }

      outlines.add(outline);
    }

    return outlines;
  }

  /// The lines of the outlines, the outer ones first, and of those as good
  /// the ones whose ends are the farthest from each other.
  static List<MPSketchLine> _sortedOutlineLines(MPScrapSketch sketch) {
    double gapOf(MPSketchLine line) =>
        (line.points.last - line.points.first).distance;

    final List<MPSketchLine> lines = <MPSketchLine>[];

    for (final MPSketchLine line in sketch.lines.values) {
      if (line.outline == THOptionChoicesOutlineType.none) {
        continue;
      }

      final int place = lines.indexWhere(
        (MPSketchLine other) =>
            ((other.outline == line.outline) && (gapOf(other) < gapOf(line))) ||
            ((other.outline == THOptionChoicesOutlineType.inChoice) &&
                (line.outline == THOptionChoicesOutlineType.out)),
      );

      lines.insert((place < 0) ? lines.length : place, line);
    }

    return lines;
  }

  /// The line of [candidates] whose nearest end to [end] is nearer than
  /// [start], where the outline would close.
  static _OutlineStep? _nextStep({
    required Offset end,
    required Offset start,
    required Iterable<MPSketchLine> candidates,
  }) {
    _OutlineStep? nearest;
    double nearestDistance = (end - start).distance;

    for (final MPSketchLine line in candidates) {
      if (line.isClosed) {
        continue;
      }

      for (final bool isBackwards in const <bool>[true, false]) {
        final _OutlineStep step = _OutlineStep(line, isBackwards: isBackwards);
        final double distance = (step.pointAt(0) - end).distance;

        if (distance <= nearestDistance) {
          nearest = step;
          nearestDistance = distance;
        }
      }
    }

    return nearest;
  }

  static List<MPScrapOpening> _openingsOf(
    List<_OutlineStep> outline,
    MPScrapKey key,
  ) {
    /// Each point of the outline, and whether there is a wall after it.
    final List<(MPJoinPoint, bool)> points = <(MPJoinPoint, bool)>[];

    for (final (int stepIndex, _OutlineStep step) in outline.indexed) {
      final _OutlineStep next = outline[(stepIndex + 1) % outline.length];

      for (int position = 0; position < step.length; position++) {
        final bool isLast = (position == (step.length - 1));

        points.add((
          (scrap: key, mpID: step.line.mpID, index: step.indexAt(position)),
          isLast
              ? ((next.pointAt(0) == step.pointAt(position)) &&
                    next.startsWithWall)
              : step.isWallAfter(position),
        ));
      }
    }

    final List<MPScrapOpening> openings = <MPScrapOpening>[];
    final int count = points.length;

    for (int index = 0; index < count; index++) {
      final bool isWallBefore = points[(index - 1 + count) % count].$2;

      if (!isWallBefore || points[index].$2) {
        continue;
      }

      int end = index + 1;

      while (!points[end % count].$2) {
        end++;
      }

      openings.add((start: points[index].$1, end: points[end % count].$1));
    }

    return openings;
  }
}
