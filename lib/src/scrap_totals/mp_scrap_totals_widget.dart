// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals.dart';
import 'package:mapiah/src/scrap_totals/mp_scrap_totals_controller.dart';
import 'package:material_ui/material_ui.dart';

/// A card over the drawing with the totals of the active scrap, which follow
/// what is drawn. Nothing at all while the setting is off.
class MPScrapTotalsWidget extends StatelessWidget {
  final TH2FileEditController th2FileEditController;

  /// Where the card goes over the drawing.
  final Alignment alignment;

  /// Between the card and the bottom of the drawing.
  final double bottom;

  /// In a column at the bottom of the drawing, instead of in its stack.
  final bool isInColumn;

  const MPScrapTotalsWidget({
    required this.th2FileEditController,
    this.alignment = Alignment.bottomCenter,
    this.bottom = mpScrapTotalsBottomMargin,
    this.isInColumn = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) =>
      isInColumn ? _placedCard() : Positioned.fill(child: _placedCard());

  Widget _placedCard() => Observer(
    builder: (BuildContext context) {
      final MPScrapTotals? totals =
          th2FileEditController.scrapTotalsController.totals;

      return (totals == null)
          ? const SizedBox.shrink()
          : Align(
              alignment: alignment,
              heightFactor: isInColumn ? 1 : null,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  mpScrapTotalsMargin,
                  mpScrapTotalsMargin,
                  mpScrapTotalsMargin,
                  bottom,
                ),
                child: _card(context, totals),
              ),
            );
    },
  );

  Widget _card(BuildContext context, MPScrapTotals totals) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final AppLocalizations texts = mpLocator.appLocalizations;

    return Material(
      key: const ValueKey<String>('MPScrapTotalsCard'),
      color: colorScheme.surfaceContainerHigh,
      elevation: mpScrapTotalsElevation,
      borderRadius: BorderRadius.circular(mpScrapTotalsRadius),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Flexible(
            child: Padding(
              padding: const EdgeInsets.all(mpScrapTotalsPadding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _row(
                    colorScheme,
                    totals.isPlan
                        ? texts.mpScrapTotalsFloorArea
                        : texts.mpScrapTotalsSectionArea,
                    (totals.area == null)
                        ? texts.mpScrapTotalsNoWalls
                        : _text(totals.area!, totals.unit, isArea: true),
                  ),
                  _row(
                    colorScheme,
                    texts.mpScrapTotalsWallLength,
                    _text(totals.wallLength, totals.unit),
                  ),
                  _row(
                    colorScheme,
                    texts.mpScrapTotalsStations,
                    '${totals.stationCount}',
                  ),
                  Text(
                    texts.mpScrapTotalsElements(
                      totals.pointCount,
                      totals.lineCount,
                      totals.areaCount,
                    ),
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                  if (totals.unit == null)
                    Text(
                      texts.mpScrapTotalsNoScale,
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            key: const ValueKey<String>('MPScrapTotalsClose'),
            tooltip: texts.mpScrapTotalsHide,
            icon: const Icon(Icons.close),
            onPressed: MPScrapTotalsController.toggleSetting,
          ),
        ],
      ),
    );
  }

  Widget _row(ColorScheme colorScheme, String label, String value) => Text.rich(
    TextSpan(
      text: '$label  ',
      style: TextStyle(color: colorScheme.onSurface),
      children: <InlineSpan>[
        TextSpan(
          text: value,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  static String _text(
    double value,
    THLengthUnitType? unit, {
    bool isArea = false,
  }) {
    final String number = value.toStringAsFixed(
      (value < mpScrapTotalsDecimalsBelow) ? 1 : 0,
    );

    if (unit == null) {
      return number;
    }

    final String unitText = MPTextToUser.getLengthUnitTypeAbbreviation(unit);

    return '$number $unitText${isArea ? '²' : ''}';
  }
}
