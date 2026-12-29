// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/controllers/auxiliary/th_point_paint.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/neighboring_scraps/mp_foreign_line_painting.dart';
import 'package:mapiah/src/neighboring_scraps/mp_neighboring_scraps_finder.dart';
import 'package:mapiah/src/painters/th_line_painter_line_segment.dart';
import 'package:mapiah/src/painters/th_point_painter.dart';
import 'package:mapiah/src/widgets/mixins/mp_line_painting_mixin.dart';
import 'package:material_ui/material_ui.dart' show CustomPainter;

/// Builds the painters of the neighboring scraps, in the drawing of the scrap
/// being drawn: with the same symbols as its own elements.
class MPNeighboringScrapsPaintersAux with MPLinePaintingMixin {
  static const double _radiansPerDegree = math.pi / 180;

  final TH2FileEditController th2FileEditController;

  /// The one whose painters are being built.
  final MPNeighboringScrap neighbor;

  const MPNeighboringScrapsPaintersAux({
    required this.th2FileEditController,
    required this.neighbor,
  });

  /// Those of [neighbors], bottom first: as Therion does, the first scrap
  /// and the first element of each one are on top.
  static List<CustomPainter> of({
    required TH2FileEditController th2FileEditController,
    required List<MPNeighboringScrap> neighbors,
  }) => <CustomPainter>[
    for (final MPNeighboringScrap neighbor in neighbors.reversed)
      ...MPNeighboringScrapsPaintersAux(
        th2FileEditController: th2FileEditController,
        neighbor: neighbor,
      ).painters(),
  ];

  List<CustomPainter> painters() {
    final TH2File th2File = neighbor.sketch.th2File;

    return <CustomPainter>[
      for (final int mpID
          in neighbor.sketch.scrap.getDrawableChildrenMPIDs().reversed)
        ...switch (th2File.elementByMPID(mpID)) {
          final THPoint point when MPCommandOptionAux.isTHVisible(point) =>
            <CustomPainter>[_pointPainter(point)],
          final THLine line when _isLineVisible(line, th2File) =>
            getLinePainters(
              line: line,
              isLineSelected: false,
              showLineDirectionTicks: false,
              isFromActiveScrap: true,
              th2FileEditController: th2FileEditController,
              foreign: MPForeignLinePainting(
                th2File: th2File,
                isMirrored: neighbor.isMirrored,
              ),
            ),
          _ => const <CustomPainter>[],
        },
    ];
  }

  static bool _isLineVisible(THLine line, TH2File th2File) {
    final int? areaMPID = th2File.getAreaMPIDByLineMPID(line.mpID);

    return MPCommandOptionAux.isTHVisible(
      (areaMPID == null) ? line : th2File.areaByMPID(areaMPID),
    );
  }

  CustomPainter _pointPainter(THPoint point) {
    final Offset position = point.position.coordinates;
    final THPointPaint pointPaint = th2FileEditController.visualController
        .getUnselectedPointPaint(point: point, isFromActiveScrap: true);

    return THPointPainter(
      position: neighbor.place(position),
      pointPaint: pointPaint.copyWith(
        rotation: point.hasOption(THCommandOptionType.orientation)
            ? (neighbor.azimuthAt(
                    position,
                    pointPaint.rotation / _radiansPerDegree,
                  ) *
                  _radiansPerDegree)
            : null,
        highlightBorders: const <Paint>[],
      ),
      th2FileEditController: th2FileEditController,
    );
  }

  @override
  (
    LinkedHashMap<int, THLinePainterLineSegment>,
    LinkedHashMap<int, THLineSegment>,
  )
  getLineSegmentsAndEndpointsMaps({
    required THLine line,
    required TH2File th2File,
    required bool returnLineSegments,
  }) {
    final (
      LinkedHashMap<int, THLinePainterLineSegment> segments,
      LinkedHashMap<int, THLineSegment> endpoints,
    ) = super.getLineSegmentsAndEndpointsMaps(
      line: line,
      th2File: th2File,
      returnLineSegments: returnLineSegments,
    );

    return (
      LinkedHashMap<int, THLinePainterLineSegment>.of(
        segments.map(
          (int mpID, THLinePainterLineSegment segment) =>
              MapEntry<int, THLinePainterLineSegment>(mpID, _placed(segment)),
        ),
      ),
      endpoints,
    );
  }

  THLinePainterLineSegment _placed(THLinePainterLineSegment segment) {
    final Offset end = Offset(segment.x, segment.y);
    final Offset placedEnd = neighbor.place(end);
    final double? lSize = (segment.lSize == null)
        ? null
        : (segment.lSize! * neighbor.scaleAt(end));
    final double? orientation = (segment.orientation == null)
        ? null
        : neighbor.azimuthAt(end, segment.orientation!);

    if (segment is! THLinePainterBezierCurveLineSegment) {
      return THLinePainterStraightLineSegment(
        x: placedEnd.dx,
        y: placedEnd.dy,
        lSize: lSize,
        orientation: orientation,
      );
    }

    final Offset controlPoint1 = neighbor.place(
      Offset(segment.controlPoint1X, segment.controlPoint1Y),
    );
    final Offset controlPoint2 = neighbor.place(
      Offset(segment.controlPoint2X, segment.controlPoint2Y),
    );

    return THLinePainterBezierCurveLineSegment(
      x: placedEnd.dx,
      y: placedEnd.dy,
      controlPoint1X: controlPoint1.dx,
      controlPoint1Y: controlPoint1.dy,
      controlPoint2X: controlPoint2.dx,
      controlPoint2Y: controlPoint2.dy,
      lSize: lSize,
      orientation: orientation,
    );
  }
}
