// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/painters/th_elements_painter.dart';
import 'package:mapiah/src/painters/th_point_painter.dart';
import 'package:mapiah/src/quick_drawing/mp_quick_drawing_bar.dart';
import 'package:mapiah/src/quick_drawing/mp_scatter_brush.dart';
import 'package:material_ui/material_ui.dart';

/// While the point tool is in use, the switch of the brush and, when it is
/// on, how it scatters.
class MPScatterBrushBar extends StatelessWidget {
  static const double _smallestDot = 6;
  static const double _dotStep = 6;

  final TH2FileEditController controller;

  /// See [MPQuickDrawingBar.isInColumn].
  final bool isInColumn;

  const MPScatterBrushBar({
    required this.controller,
    this.isInColumn = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Observer(
    builder: (_) {
      final MPScatterBrush brush = controller.scatterBrush;

      if (!brush.isPointToolInUse) {
        return const SizedBox.shrink();
      }

      final AppLocalizations texts = mpLocator.appLocalizations;

      return MPQuickDrawingBar(
        isInColumn: isInColumn,
        children: <Widget>[
          MPQuickDrawingChoice(
            key: const ValueKey<String>('MPScatterBrush|on'),
            controller: controller,
            icon: Icons.brush_outlined,
            label: texts.quickDrawingBrush,
            tooltip: texts.quickDrawingBrushTooltip,
            isOn: brush.isInUse,
            onTap: brush.toggle,
          ),
          if (brush.isInUse) ...<Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const MPQuickDrawingDivider(),
                for (final MPBrushWidth width in MPBrushWidth.values)
                  MPQuickDrawingChoice(
                    key: ValueKey<String>('MPScatterBrush|${width.name}'),
                    controller: controller,
                    icon: Icons.circle,
                    dotDiameter: _smallestDot + (width.index * _dotStep),
                    tooltip: switch (width) {
                      MPBrushWidth.narrow => texts.quickDrawingBrushNarrow,
                      MPBrushWidth.medium => texts.quickDrawingBrushMedium,
                      MPBrushWidth.wide => texts.quickDrawingBrushWide,
                    },
                    isOn: width == MPScatterBrush.width,
                    onTap: () => MPScatterBrush.width = width,
                  ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const MPQuickDrawingDivider(),
                for (final MPBrushDensity density in MPBrushDensity.values)
                  MPQuickDrawingChoice(
                    key: ValueKey<String>('MPScatterBrush|${density.name}'),
                    controller: controller,
                    icon: switch (density) {
                      MPBrushDensity.sparse => Icons.more_horiz,
                      MPBrushDensity.normal => Icons.apps,
                      MPBrushDensity.dense => Icons.grain,
                    },
                    tooltip: switch (density) {
                      MPBrushDensity.sparse => texts.quickDrawingBrushSparse,
                      MPBrushDensity.normal => texts.quickDrawingBrushNormal,
                      MPBrushDensity.dense => texts.quickDrawingBrushDense,
                    },
                    isOn: density == MPScatterBrush.density,
                    onTap: () => MPScatterBrush.density = density,
                  ),
                const MPQuickDrawingDivider(),
                MPQuickDrawingChoice(
                  key: const ValueKey<String>('MPScatterBrush|varied'),
                  controller: controller,
                  icon: Icons.shuffle,
                  tooltip: texts.quickDrawingBrushVaried,
                  isOn: MPScatterBrush.isVaried,
                  onTap: () =>
                      MPScatterBrush.isVaried = !MPScatterBrush.isVaried,
                ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

/// The symbols of the stroke being drawn and the edge of the brush.
class MPScatterBrushWidget extends StatelessWidget {
  final TH2FileEditController controller;

  const MPScatterBrushWidget({required this.controller, super.key});

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).colorScheme.primary;

    return Observer(
      builder: (_) {
        final MPScatterBrush brush = controller.scatterBrush;

        brush.redrawTrigger;

        final Offset? place = brush.place;

        if (place == null) {
          return const SizedBox.shrink();
        }

        return RepaintBoundary(
          child: CustomPaint(
            size: controller.screenSize,
            painter: THElementsPainter(
              th2FileEditController: controller,
              painters: <CustomPainter>[
                for (final THPoint point in brush.points)
                  THPointPainter(
                    position: point.position.coordinates,
                    pointPaint: controller.visualController
                        .getUnselectedPointPaint(
                          point: point,
                          isFromActiveScrap: true,
                        ),
                    th2FileEditController: controller,
                  ),
                _BrushEdgePainter(
                  place: place,
                  radius: brush.radiusOnCanvas,
                  thickness: controller.scaleScreenToCanvas(1.5),
                  color: color,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BrushEdgePainter extends CustomPainter {
  final Offset place;
  final double radius;
  final double thickness;
  final Color color;

  const _BrushEdgePainter({
    required this.place,
    required this.radius,
    required this.thickness,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(
    place,
    radius,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = color,
  );

  @override
  bool shouldRepaint(_BrushEdgePainter oldDelegate) =>
      (place != oldDelegate.place) ||
      (radius != oldDelegate.radius) ||
      (thickness != oldDelegate.thickness) ||
      (color != oldDelegate.color);
}
