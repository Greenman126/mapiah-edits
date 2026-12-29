// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/mp_geometry_aux.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';

/// A straight line or, with control points, a Bézier curve of an outline.
/// [lineMPID] is the line it is a part of, or null for the straight lines that
/// close the gaps between lines.
typedef MPOutlineCurve = ({
  int? lineMPID,
  Offset from,
  Offset? c1,
  Offset? c2,
  Offset to,
});

/// A closed part of a border of a scrap, as Therion joins its lines.
typedef MPOutlineContour = ({bool isOuter, List<MPOutlineCurve> curves});

/// The border of a scrap: where Therion cuts off what is drawn in it.
class MPScrapOutline {
  /// Outer contours go one way and inner ones the other, so that what is inside
  /// a pillar is out of the scrap.
  final Path path;

  /// The boxes of the curves of [path].
  final List<Rect> _curveBounds;

  const MPScrapOutline._(this.path, this._curveBounds);

  /// Whether [area] is all inside or all outside, or null when the border goes
  /// through it, or near it.
  bool? isInside(Rect area) =>
      _curveBounds.any((Rect bounds) => _touch(bounds, area))
      ? null
      : path.contains(area.center);

  /// `Rect.overlaps` is never true for the box of a horizontal or vertical line.
  static bool _touch(Rect a, Rect b) =>
      (a.left <= b.right) &&
      (a.right >= b.left) &&
      (a.top <= b.bottom) &&
      (a.bottom >= b.top);
}

/// A line of the border, seen from its start to its end, and what it is joined
/// to.
class _OutlineLine {
  final List<MPOutlineCurve> curves;
  final bool isOuter;
  final bool isClosed;

  bool isFirstFree;
  bool isLastFree;
  bool isUsed = false;

  _OutlineLine({
    required this.curves,
    required this.isOuter,
    required this.isClosed,
  }) : isFirstFree = !isClosed,
       isLastFree = !isClosed;

  Offset get first => curves.first.from;

  Offset get last => curves.last.to;

  double get gap => (last - first).distance;
}

/// Finds the outline of a scrap as Therion does (`thscrap::get_outline` and the
/// `draw_upscrap` macro), and which elements it cuts off
/// (`thexpmap::export_mp`).
class MPScrapOutlineAux {
  static const Set<THPointType> _pointTypesClippedByDefault = <THPointType>{
    THPointType.bedrock,
    THPointType.blocks,
    THPointType.clay,
    THPointType.debris,
    THPointType.guano,
    THPointType.ice,
    THPointType.mudcrack,
    THPointType.pebbles,
    THPointType.raft,
    THPointType.sand,
    THPointType.water,
  };

  static const Set<THPointType> _pointTypesNeverClipped = <THPointType>{
    THPointType.altitude,
    THPointType.date,
    THPointType.height,
    THPointType.label,
    THPointType.passageHeight,
    THPointType.remark,
    THPointType.station,
    THPointType.stationName,
  };

  static const Set<THLineType> _lineTypesNotClippedByDefault = <THLineType>{
    THLineType.arrow,
    THLineType.gradient,
    THLineType.label,
    THLineType.mapConnection,
    THLineType.section,
    THLineType.waterFlow,
  };

  /// Whether the border of its scrap cuts [element] off.
  static bool isClipped(THElement element) {
    if ((element is THPoint) &&
        _pointTypesNeverClipped.contains(element.pointType)) {
      return false;
    }

    final THCommandOption? option = (element is THHasOptionsMixin)
        ? element.getOption(THCommandOptionType.clip)
        : null;

    if (option is THClipCommandOption) {
      return option.choice == THOptionChoicesOnOffType.on;
    }

    return switch (element) {
      THPoint() => _pointTypesClippedByDefault.contains(element.pointType),
      THLine() =>
        !isBorder(element) &&
            !_lineTypesNotClippedByDefault.contains(element.lineType),
      THArea() => true,
      _ => false,
    };
  }

  /// Which border of its scrap [line] is a part of: by default, walls are of
  /// the outer one and the others of none.
  static THOptionChoicesOutlineType outlineType(THLine line) {
    final THCommandOption? option = line.getOption(THCommandOptionType.outline);

    if (option is THOutlineCommandOption) {
      return option.choice;
    }

    return (line.lineType == THLineType.wall)
        ? THOptionChoicesOutlineType.out
        : THOptionChoicesOutlineType.none;
  }

  /// Whether [line] is a part of the outer or an inner border of its scrap.
  static bool isBorder(THLine line) =>
      outlineType(line) != THOptionChoicesOutlineType.none;

  /// The outline of [scrap], or null when it has no lines for one: nothing is
  /// cut off then.
  static MPScrapOutline? outlineOf(THScrap scrap, {required TH2File th2File}) {
    final List<MPOutlineContour> contours = contoursOf(scrap, th2File: th2File);

    if (contours.isEmpty) {
      return null;
    }

    final Path path = Path();
    final List<Rect> curveBounds = <Rect>[];

    for (final MPOutlineContour contour in contours) {
      _addContour(contour, path: path, curveBounds: curveBounds);
    }

    return MPScrapOutline._(path, curveBounds);
  }

  /// The closed contours of the borders of [scrap], outer ones first.
  static List<MPOutlineContour> contoursOf(
    THScrap scrap, {
    required TH2File th2File,
  }) {
    final List<_OutlineLine> lines = _orderedLines(scrap, th2File: th2File);
    final List<MPOutlineContour> contours = <MPOutlineContour>[];

    _markJoinedEnds(lines);

    for (int i = 0; i < lines.length; i++) {
      if (!lines[i].isUsed) {
        contours.add((
          isOuter: lines[i].isOuter,
          curves: _withoutGaps(_contourFrom(lines, i)),
        ));
      }
    }

    return contours;
  }

  /// The lines of the border, in the order in which contours are started: outer
  /// ones first and, of each kind, usually those with the farthest ends.
  static List<_OutlineLine> _orderedLines(
    THScrap scrap, {
    required TH2File th2File,
  }) {
    final List<_OutlineLine> ordered = <_OutlineLine>[];

    for (final THElement child in scrap.getChildren(th2File)) {
      final _OutlineLine? line = (child is THLine)
          ? _outlineLine(child, th2File: th2File)
          : null;

      if (line == null) {
        continue;
      }

      if (ordered.isNotEmpty && !ordered.first.isOuter && line.isOuter) {
        ordered.insert(0, line);

        continue;
      }

      final int index = ordered.indexWhere(
        (_OutlineLine other) =>
            (other.isOuter == line.isOuter) && (other.gap < line.gap),
      );

      ordered.insert((index < 0) ? ordered.length : index, line);
    }

    return ordered;
  }

  static _OutlineLine? _outlineLine(THLine line, {required TH2File th2File}) {
    final THOptionChoicesOutlineType type = outlineType(line);
    final List<THLineSegment> segments = line.getLineSegments(th2File);

    if ((type == THOptionChoicesOutlineType.none) || (segments.length < 2)) {
      return null;
    }

    final Offset first = segments.first.endPoint.coordinates;
    final THCommandOption? closeOption = line.getOption(
      THCommandOptionType.close,
    );
    final THOptionChoicesOnOffAutoType close =
        (closeOption is THCloseCommandOption)
        ? closeOption.choice
        : THOptionChoicesOnOffAutoType.auto;
    final bool isClosed =
        (close == THOptionChoicesOnOffAutoType.on) ||
        ((close == THOptionChoicesOnOffAutoType.auto) &&
            (first == segments.last.endPoint.coordinates));
    final List<MPOutlineCurve> curves = <MPOutlineCurve>[];
    Offset from = first;

    for (int i = 1; i < segments.length; i++) {
      final THLineSegment segment = segments[i];
      final bool isLast = (i == segments.length - 1);
      final bool isCurve = segment is THBezierCurveLineSegment;

      /// Closing a line moves its last point to the first one.
      final Offset to = (isClosed && isLast)
          ? first
          : segment.endPoint.coordinates;

      curves.add((
        lineMPID: line.mpID,
        from: from,
        c1: isCurve ? segment.controlPoint1.coordinates : null,
        c2: isCurve ? segment.controlPoint2.coordinates : null,
        to: to,
      ));
      from = to;
    }

    return _OutlineLine(
      curves: MPCommandOptionAux.isReversed(line) ? _reversed(curves) : curves,
      isOuter: (type == THOptionChoicesOutlineType.out),
      isClosed: isClosed,
    );
  }

  static List<MPOutlineCurve> _reversed(List<MPOutlineCurve> curves) =>
      <MPOutlineCurve>[
        for (final MPOutlineCurve curve in curves.reversed)
          (
            lineMPID: curve.lineMPID,
            from: curve.to,
            c1: curve.c2,
            c2: curve.c1,
            to: curve.from,
          ),
      ];

  /// Marks the ends that are exactly at the end of another line. The others are
  /// preferred when a contour goes on with the nearest line.
  static void _markJoinedEnds(List<_OutlineLine> lines) {
    for (int i = 0; i < lines.length; i++) {
      final _OutlineLine a = lines[i];

      for (final _OutlineLine b in lines.skip(i + 1)) {
        if (a.isOuter != b.isOuter) {
          continue;
        }

        if (a.isFirstFree && b.isFirstFree && (a.first == b.first)) {
          a.isFirstFree = false;
          b.isFirstFree = false;
        }
        if (a.isFirstFree && b.isLastFree && (a.first == b.last)) {
          a.isFirstFree = false;
          b.isLastFree = false;
        }
        if (a.isLastFree && b.isFirstFree && (a.last == b.first)) {
          a.isLastFree = false;
          b.isFirstFree = false;
        }
        if (a.isLastFree && b.isLastFree && (a.last == b.last)) {
          a.isLastFree = false;
          b.isLastFree = false;
        }
      }
    }
  }

  /// The contour that starts with the line at [index]: it goes on with the
  /// nearest line until its own start is nearer.
  static List<MPOutlineCurve> _contourFrom(
    List<_OutlineLine> lines,
    int index,
  ) {
    final _OutlineLine start = lines[index]..isUsed = true;
    final List<MPOutlineCurve> contour = List<MPOutlineCurve>.of(start.curves);

    while (!start.isClosed) {
      final Offset end = contour.last.to;
      final List<_OutlineLine> candidates = lines
          .skip(index + 1)
          .where(
            (_OutlineLine line) =>
                !line.isUsed && (line.isOuter == start.isOuter),
          )
          .toList();
      final double closingDistance = (end - start.first).distance;
      final ({_OutlineLine line, bool isReversed})? next =
          _nearestLine(
            candidates,
            end: end,
            maximumDistance: closingDistance,
            alsoJoinedEnds: false,
          ) ??
          _nearestLine(
            candidates,
            end: end,
            maximumDistance: closingDistance,
            alsoJoinedEnds: true,
          );

      if (next == null) {
        break;
      }

      next.line.isUsed = true;
      contour.addAll(
        next.isReversed ? _reversed(next.line.curves) : next.line.curves,
      );
    }

    return contour;
  }

  static ({_OutlineLine line, bool isReversed})? _nearestLine(
    List<_OutlineLine> candidates, {
    required Offset end,
    required double maximumDistance,
    required bool alsoJoinedEnds,
  }) {
    ({_OutlineLine line, bool isReversed})? nearest;
    double nearestDistance = maximumDistance;

    for (final _OutlineLine line in candidates) {
      final double lastDistance = (line.last - end).distance;
      final double firstDistance = (line.first - end).distance;

      if ((lastDistance <= nearestDistance) &&
          (alsoJoinedEnds || line.isLastFree || (lastDistance == 0))) {
        nearest = (line: line, isReversed: true);
        nearestDistance = lastDistance;
      }
      if ((firstDistance <= nearestDistance) &&
          (alsoJoinedEnds || line.isFirstFree || (firstDistance == 0))) {
        nearest = (line: line, isReversed: false);
        nearestDistance = firstDistance;
      }
    }

    return nearest;
  }

  static void _addContour(
    MPOutlineContour contour, {
    required Path path,
    required List<Rect> curveBounds,
  }) {
    final List<MPOutlineCurve> closed = contour.curves;
    double doubleArea = 0;

    for (final MPOutlineCurve curve in closed) {
      doubleArea += MPGeometryAux.bezierDoubleAreaToOrigin(
        curve.from,
        curve.c1 ?? Offset.lerp(curve.from, curve.to, 1 / 3)!,
        curve.c2 ?? Offset.lerp(curve.from, curve.to, 2 / 3)!,
        curve.to,
      );
    }

    final List<MPOutlineCurve> oriented = ((doubleArea > 0) == contour.isOuter)
        ? _reversed(closed)
        : closed;

    path.moveTo(oriented.first.from.dx, oriented.first.from.dy);
    for (final MPOutlineCurve curve in oriented) {
      final Offset? c1 = curve.c1;
      final Offset? c2 = curve.c2;
      Rect bounds = Rect.fromPoints(curve.from, curve.to);

      if ((c1 == null) || (c2 == null)) {
        path.lineTo(curve.to.dx, curve.to.dy);
      } else {
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, curve.to.dx, curve.to.dy);
        bounds = bounds.expandToInclude(Rect.fromPoints(c1, c2));
      }
      curveBounds.add(bounds);
    }
    path.close();
  }

  /// [contour] with straight lines where one line doesn't end where the next
  /// one starts, and from its end to its start.
  static List<MPOutlineCurve> _withoutGaps(List<MPOutlineCurve> contour) {
    final List<MPOutlineCurve> closed = <MPOutlineCurve>[];
    Offset end = contour.last.to;

    for (final MPOutlineCurve curve in contour) {
      if (curve.from != end) {
        closed.add((
          lineMPID: null,
          from: end,
          c1: null,
          c2: null,
          to: curve.from,
        ));
      }
      closed.add(curve);
      end = curve.to;
    }

    return closed;
  }
}
