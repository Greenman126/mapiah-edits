// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/measuring/mp_scrap_ruler.dart';

/// Measurements as the user reads them.
class MPMeasureTexts {
  const MPMeasureTexts._();

  static String length(double value, {required THLengthUnitType? unit}) {
    final String number = value.toStringAsFixed(
      (value < mpMeasureTwoDecimalsBelow) ? 2 : 1,
    );

    return (unit == null)
        ? mpLocator.appLocalizations.mpMeasurePoints(number)
        : '$number ${MPTextToUser.getLengthUnitTypeAbbreviation(unit)}';
  }

  static String direction(
    MPScrapMeasurement measurement, {
    required MPScrapRuler ruler,
  }) => ruler.isPlan
      ? '${measurement.bearing.round() % mpDegreesInCircle.round()}°'
      : _signed(measurement.inclination);

  /// Everything about [measurements], the last one first.
  static String readout(
    List<MPScrapMeasurement> measurements, {
    required MPScrapRuler ruler,
  }) {
    final AppLocalizations texts = mpLocator.appLocalizations;
    final MPScrapMeasurement last = measurements.last;
    final String length = MPMeasureTexts.length(last.length, unit: ruler.unit);
    final String direction = MPMeasureTexts.direction(last, ruler: ruler);
    final String lastText = ruler.isPlan
        ? texts.mpMeasurePlan(length, direction)
        : texts.mpMeasureElevation(
            length,
            direction,
            MPMeasureTexts.length(last.vector.dx.abs(), unit: ruler.unit),
            MPMeasureTexts.length(last.vector.dy.abs(), unit: ruler.unit),
          );
    final double total = measurements.fold(
      0,
      (double sum, MPScrapMeasurement measurement) => sum + measurement.length,
    );

    return <String>[
      lastText,
      if (measurements.length > 1)
        texts.mpMeasureTotal(MPMeasureTexts.length(total, unit: ruler.unit)),
      if (ruler.unit == null)
        texts.mpMeasureNoScale
      else if (!ruler.isTurnKnown)
        texts.mpMeasureUpIsNorth(ruler.isPlan ? 'plan' : 'other'),
    ].where((String text) => text.isNotEmpty).join('\n');
  }

  static String _signed(double degrees) {
    final int rounded = degrees.round();

    return (rounded > 0) ? '+$rounded°' : '$rounded°';
  }
}
