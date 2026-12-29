// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/measuring/mp_measure_painter.dart';
import 'package:mapiah/src/measuring/mp_measure_texts.dart';
import 'package:mapiah/src/measuring/mp_scrap_ruler.dart';
import 'package:material_ui/material_ui.dart';

/// Over the drawing while the measuring tool is in use: what it measured, and
/// its numbers in a card that a finger doesn't cover, with the way to clear
/// them. It only takes the pointer on the card.
class MPMeasureWidget extends StatelessWidget {
  final TH2FileEditController th2FileEditController;

  /// Between the top of the drawing and the card.
  final double top;

  /// Between the right side of the drawing and what the card can use.
  final double right;

  const MPMeasureWidget({
    required this.th2FileEditController,
    this.top = mpMeasureCardMargin,
    this.right = mpMeasureCardMargin,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Observer(
      builder: (_) {
        if (!th2FileEditController.isMeasuring) {
          return const SizedBox.shrink();
        }

        final List<Offset> points =
            th2FileEditController.measureController.points;
        final MPScrapRuler? ruler =
            th2FileEditController.measureController.ruler;
        final List<MPScrapMeasurement> measurements =
            th2FileEditController.measureController.measurements;

        /// Read for MobX: the drawing moved.
        th2FileEditController.redrawTriggerAllElements;

        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  child: CustomPaint(
                    painter: MPMeasurePainter(
                      points: points
                          .map(th2FileEditController.offsetCanvasToScreen)
                          .toList(),
                      labels: (ruler == null)
                          ? const <String>[]
                          : <String>[
                              for (final MPScrapMeasurement measurement
                                  in measurements)
                                MPMeasureTexts.length(
                                  measurement.length,
                                  unit: ruler.unit,
                                ),
                            ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: top,
              left: mpMeasureCardMargin,
              right: right,
              child: Center(
                child: _card(
                  context,
                  (measurements.isEmpty || (ruler == null))
                      ? mpLocator.appLocalizations.mpMeasureHint
                      : MPMeasureTexts.readout(measurements, ruler: ruler),
                  canClear: points.isNotEmpty,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _card(BuildContext context, String text, {required bool canClear}) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Material(
      key: const ValueKey<String>('MPMeasureCard'),
      color: colorScheme.surfaceContainerHigh,
      elevation: mpMeasureCardElevation,
      borderRadius: BorderRadius.circular(mpMeasureCardRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: mpMeasureCardMaxWidth),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Padding(
                padding: const EdgeInsets.all(mpMeasureCardPadding),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.onSurface),
                ),
              ),
            ),
            if (canClear)
              IconButton(
                key: const ValueKey<String>('MPMeasureClear'),
                tooltip: mpLocator.appLocalizations.mpMeasureClear,
                icon: const Icon(Icons.close),
                onPressed: th2FileEditController.measureController.clear,
              ),
          ],
        ),
      ),
    );
  }
}
