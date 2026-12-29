// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/suggested_walls/mp_suggested_walls_controller.dart';
import 'package:mapiah/src/suggested_walls/mp_suggested_walls_painter.dart';
import 'package:mapiah/src/suggested_walls/mp_wall_suggestion.dart';
import 'package:material_ui/material_ui.dart';

/// Over the drawing while walls are suggested: the walls, dashed, and a card
/// to add them or not. It only takes the pointer on the card.
class MPSuggestedWallsWidget extends StatelessWidget {
  final TH2FileEditController th2FileEditController;

  /// Between the top of the drawing and the card.
  final double top;

  /// Between the right side of the drawing and what the card can use.
  final double right;

  const MPSuggestedWallsWidget({
    required this.th2FileEditController,
    this.top = mpSuggestedWallsCardMargin,
    this.right = mpSuggestedWallsCardMargin,
    super.key,
  });

  MPSuggestedWallsController get _controller =>
      th2FileEditController.suggestedWallsController;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Observer(
      builder: (_) {
        if (!_controller.isShowing) {
          return const SizedBox.shrink();
        }

        /// Read for MobX: the drawing moved.
        th2FileEditController.redrawTriggerAllElements;

        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  child: CustomPaint(
                    painter: MPSuggestedWallsPainter(
                      walls: <Path>[
                        for (final MPSuggestedWall wall
                            in _controller.suggestion?.walls ??
                                const <MPSuggestedWall>[])
                          _pathOf(wall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: top,
              left: mpSuggestedWallsCardMargin,
              right: right,
              child: Center(child: _card(context)),
            ),
          ],
        );
      },
    ),
  );

  Path _pathOf(MPSuggestedWall wall) {
    final List<Offset> points = wall.points
        .map(th2FileEditController.offsetCanvasToScreen)
        .toList();
    final Path path = Path()..moveTo(points.first.dx, points.first.dy);

    for (final (int index, (Offset, Offset) controls)
        in wall.controlPoints.indexed) {
      final Offset first = th2FileEditController.offsetCanvasToScreen(
        controls.$1,
      );
      final Offset second = th2FileEditController.offsetCanvasToScreen(
        controls.$2,
      );
      final Offset end = points[index + 1];

      path.cubicTo(first.dx, first.dy, second.dx, second.dy, end.dx, end.dy);
    }

    return path;
  }

  Widget _card(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final AppLocalizations texts = mpLocator.appLocalizations;
    final MPWallSuggestion? suggestion = _controller.suggestion;
    final MPNoSuggestedWallsReason? reason = _controller.noWallsReason;
    final String text = switch (reason) {
      MPNoSuggestedWallsReason.noMeasurements =>
        texts.mpSuggestedWallsNoMeasurements,
      MPNoSuggestedWallsReason.noProject => texts.mpSuggestedWallsNoProject,
      MPNoSuggestedWallsReason.noStations => texts.mpSuggestedWallsNoStations,
      null => texts.mpSuggestedWallsFound(
        suggestion!.walls.length,
        suggestion.measuredStationCount,
        suggestion.stationCount,
      ),
    };

    return Material(
      key: const ValueKey<String>('MPSuggestedWallsCard'),
      color: colorScheme.surfaceContainerHigh,
      elevation: mpSuggestedWallsCardElevation,
      borderRadius: BorderRadius.circular(mpSuggestedWallsCardRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: mpSuggestedWallsCardMaxWidth,
        ),
        child: Padding(
          padding: const EdgeInsets.all(mpSuggestedWallsCardPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(text, style: TextStyle(color: colorScheme.onSurface)),
              if ((reason == null) && suggestion!.hasWalls)
                Text(
                  texts.mpSuggestedWallsHasWalls,
                  style: TextStyle(color: colorScheme.error),
                ),
              const SizedBox(height: mpSuggestedWallsCardPadding),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: mpSuggestedWallsCardPadding,
                  children: <Widget>[
                    TextButton(
                      key: const ValueKey<String>('MPSuggestedWallsCancel'),
                      style: TextButton.styleFrom(
                        minimumSize: mpSuggestedWallsButtonSize,
                      ),
                      onPressed: _controller.cancel,
                      child: Text(
                        (reason == null)
                            ? texts.mpButtonCancel
                            : texts.mpButtonOK,
                      ),
                    ),
                    if (reason == null)
                      FilledButton(
                        key: const ValueKey<String>('MPSuggestedWallsAdd'),
                        style: FilledButton.styleFrom(
                          minimumSize: mpSuggestedWallsButtonSize,
                        ),
                        onPressed: _controller.addWalls,
                        child: Text(texts.mpSuggestedWallsAdd),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
