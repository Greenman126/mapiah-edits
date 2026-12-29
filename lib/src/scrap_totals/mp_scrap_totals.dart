// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/mp_geometry_aux.dart';
import 'package:mapiah/src/auxiliary/mp_numeric_aux.dart';
import 'package:mapiah/src/auxiliary/mp_scrap_outline_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';

/// The size of a scrap and what is drawn in it.
class MPScrapTotals {
  static const String _invisibleSubtype = 'invisible';

  /// Null in a scrap without a scale, whose totals are in points.
  final THLengthUnitType? unit;

  final bool isPlan;

  /// What is inside the outline Therion makes from the walls, without the
  /// pillars; null without an outline.
  final double? area;

  /// How long the walls one can see are.
  final double wallLength;

  final int stationCount;
  final int pointCount;
  final int lineCount;
  final int areaCount;

  const MPScrapTotals._({
    required this.unit,
    required this.isPlan,
    required this.area,
    required this.wallLength,
    required this.stationCount,
    required this.pointCount,
    required this.lineCount,
    required this.areaCount,
  });

  factory MPScrapTotals.of(THScrap scrap, {required TH2File th2File}) {
    final THCommandOption? scale = scrap.getOption(
      THCommandOptionType.scrapScale,
    );
    final bool hasScale = scale is THScrapScaleCommandOption;
    final double lengthPerPoint = hasScale ? scale.lengthUnitsPerPoint : 1;
    final double? drawnArea = _drawnArea(scrap, th2File: th2File);
    final List<THPoint> points = scrap.getPoints(th2File).toList();
    final List<THLine> lines = scrap.getLines(th2File).toList();
    double wallLength = 0;

    for (final THLine line in lines) {
      if (line.lineType == THLineType.wall) {
        wallLength += _visibleLength(line, th2File: th2File);
      }
    }

    return MPScrapTotals._(
      unit: hasScale ? scale.unitPart.unit : null,
      isPlan:
          MPCommandOptionAux.getScrapProjectionMode(scrap) ==
          THProjectionModeType.plan,
      area: (drawnArea == null)
          ? null
          : (drawnArea * lengthPerPoint * lengthPerPoint),
      wallLength: wallLength * lengthPerPoint,
      stationCount: points
          .where((THPoint point) => point.pointType == THPointType.station)
          .length,
      pointCount: points.length,
      lineCount: lines.length,
      areaCount: scrap.getAreasMPIDs(th2File).length,
    );
  }

  /// In square points of the drawing.
  static double? _drawnArea(THScrap scrap, {required TH2File th2File}) {
    final List<MPOutlineContour> contours = MPScrapOutlineAux.contoursOf(
      scrap,
      th2File: th2File,
    );

    if (!contours.any((MPOutlineContour contour) => contour.isOuter)) {
      return null;
    }

    double area = 0;

    for (final MPOutlineContour contour in contours) {
      final double contourArea = _contourArea(contour);

      area += contour.isOuter ? contourArea : -contourArea;
    }

    return (area < 0) ? 0 : area;
  }

  static double _contourArea(MPOutlineContour contour) {
    /// From near the contour, so big coordinates don't cost precision.
    final Offset origin = contour.curves.first.from;
    double doubleArea = 0;

    for (final MPOutlineCurve curve in contour.curves) {
      final Offset from = curve.from - origin;
      final Offset to = curve.to - origin;
      final Offset? c1 = curve.c1;
      final Offset? c2 = curve.c2;

      doubleArea += MPGeometryAux.bezierDoubleAreaToOrigin(
        from,
        (c1 == null) ? Offset.lerp(from, to, 1 / 3)! : (c1 - origin),
        (c2 == null) ? Offset.lerp(from, to, 2 / 3)! : (c2 - origin),
        to,
      );
    }

    return doubleArea.abs() / 2;
  }

  /// In points of the drawing. A subtype given at a line point holds from
  /// there on.
  static double _visibleLength(THLine line, {required TH2File th2File}) {
    final List<THLineSegment> segments = line.getLineSegments(th2File);
    String? subtype = MPCommandOptionAux.getSubtype(line);
    double length = 0;

    for (int i = 1; i < segments.length; i++) {
      final THLineSegment segment = segments[i];
      final Offset from = segments[i - 1].endPoint.coordinates;
      final Offset to = segment.endPoint.coordinates;

      subtype = MPCommandOptionAux.getSubtype(segments[i - 1]) ?? subtype;

      if (subtype == _invisibleSubtype) {
        continue;
      }

      length += (segment is THBezierCurveLineSegment)
          ? MPNumericAux.bezierArcLength(
              <Offset>[
                from,
                segment.controlPoint1.coordinates,
                segment.controlPoint2.coordinates,
                to,
              ],
              mpCompleteBezierArcT,
              steps: mpScrapTotalsCurveSteps,
            )
          : (to - from).distance;
    }

    return length;
  }
}
