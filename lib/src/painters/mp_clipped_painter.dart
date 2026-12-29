// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/auxiliary/mp_scrap_outline_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/painters/types/mp_cullable_painter.dart';
import 'package:material_ui/material_ui.dart';

/// Draws what [painter] draws inside [outline].
class MPClippedPainter<T extends CustomPainter> extends CustomPainter
    implements MPElementPainter {
  final T painter;
  final MPScrapOutline outline;
  final TH2FileEditController th2FileEditController;

  /// Whether all of it is inside or outside, or null when it must be clipped.
  /// Clipping is slow, and most elements aren't near the border.
  late final bool? _isInside = outline.isInside(
    cullBounds.inflate(
      mpCanvasCullingElementMarginOnScreen / th2FileEditController.canvasScale,
    ),
  );

  MPClippedPainter({
    required this.painter,
    required this.outline,
    required this.th2FileEditController,
  }) : assert(painter is MPElementPainter);

  MPElementPainter get _elementPainter => painter as MPElementPainter;

  @override
  Rect get cullBounds => _elementPainter.cullBounds;

  @override
  void paint(Canvas canvas, Size size) => paintAll(
    canvas: canvas,
    painters: <CustomPainter>[this],
    paintOne: (CustomPainter painter) => painter.paint(canvas, size),
  );

  @override
  void paintWithin(Canvas canvas, Size size, Rect cullArea) => paintAll(
    canvas: canvas,
    painters: <CustomPainter>[this],
    paintOne: (CustomPainter painter) =>
        (painter as MPCullablePainter).paintWithin(canvas, size, cullArea),
  );

  /// Draws [painters] on [canvas], each with [paintOne], which gets what a
  /// clipped painter draws without its clipping. Clipping takes time for all
  /// of the outline, so those that follow one another share it.
  static void paintAll({
    required Canvas canvas,
    required List<CustomPainter> painters,
    required void Function(CustomPainter painter) paintOne,
  }) {
    MPScrapOutline? current;

    void clipTo(MPScrapOutline? outline) {
      if (identical(outline, current)) {
        return;
      }
      if (current != null) {
        canvas.restore();
      }
      if (outline != null) {
        canvas.save();
        canvas.clipPath(outline.path);
      }
      current = outline;
    }

    for (final CustomPainter painter in painters) {
      if (painter is! MPClippedPainter) {
        clipTo(null);
        paintOne(painter);
      } else if (painter._isInside != false) {
        /// What is all inside draws the same with the clipping as without it.
        clipTo(
          ((painter._isInside == null) || identical(painter.outline, current))
              ? painter.outline
              : null,
        );
        paintOne(painter.painter);
      }
    }
    clipTo(null);
  }

  @override
  bool shouldRepaint(covariant MPClippedPainter<T> oldDelegate) =>
      !identical(outline, oldDelegate.outline) ||
      painter.shouldRepaint(oldDelegate.painter);
}
