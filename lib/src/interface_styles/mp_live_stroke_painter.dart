// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter/foundation.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/mp_visual_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/painters/helpers/mp_line_path_painter.dart';
import 'package:mapiah/src/painters/helpers/mp_symbol_unit.dart';
import 'package:mapiah/src/painters/th_line_painter_line_segment.dart';
import 'package:material_ui/material_ui.dart';

/// The freehand stroke being drawn, already with the symbols of its type:
/// the ticks of a pit or the blocks of a wall follow the pencil.
class MPLiveStrokePainter extends CustomPainter {
  final List<Offset> canvasPoints;
  final TH2FileEditController th2FileEditController;
  final MPPLATypeSubtype typeSubtype;

  MPLiveStrokePainter({
    required this.canvasPoints,
    required this.th2FileEditController,
  }) : typeSubtype = th2FileEditController.elementEditController
           .getLineTypeAndSubtypeForNewLine();

  @override
  void paint(Canvas canvas, Size size) {
    final MPVisualController visualController =
        th2FileEditController.visualController;
    final THLineType lineType = THLineType.fromString(typeSubtype.type);
    final String? subtype = typeSubtype.hasSubtype ? typeSubtype.subtype : null;
    final Path path = Path()
      ..moveTo(canvasPoints.first.dx, canvasPoints.first.dy);

    for (final Offset point in canvasPoints.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }

    final MPLinePathPainter painter = MPLinePathPainter(
      path: path,
      vertices: canvasPoints,
      lineSegments: <THLinePainterLineSegment>[
        for (final Offset point in canvasPoints)
          THLinePainterStraightLineSegment(x: point.dx, y: point.dy),
      ],
      linePaint: visualController.getUnselectedLinePaint(
        lineType: lineType,
        subtype: subtype,
        isFromActiveScrap: true,
      ),
      lineDecorator: visualController.getLineDecorator(
        lineType,
        subtype: subtype,
      ),
      lineDecoratorColor: visualController.getLineDecoratorColor(
        lineType,
        subtype: subtype,
      ),
      symbolUnit: MPSymbolUnit(
        canvasScale: th2FileEditController.canvasScale,
        devicePixelRatio: th2FileEditController.devicePixelRatio,
        scrapLengthUnitsPerPoint:
            th2FileEditController.scrapLengthUnitsPerPoint,
        scrapLengthUnitType: th2FileEditController.scrapLengthUnitType,
      ),
      dashScale: th2FileEditController.scaleScreenToCanvas(
        1.0 / th2FileEditController.devicePixelRatio,
      ),
      isReversed: false,
      mpID: mpTH2ElementTypeIconSyntheticMPID,
      showBorder: false,
      arrowHead: THOptionChoicesArrowPositionType.end,
    );
    final Path basePath = painter.buildBasePath();

    painter
      ..paintBase(canvas, basePath)
      ..paintDecoration(canvas, basePath);
  }

  @override
  bool shouldRepaint(covariant MPLiveStrokePainter oldDelegate) =>
      !listEquals(canvasPoints, oldDelegate.canvasPoints) ||
      (typeSubtype != oldDelegate.typeSubtype);
}
