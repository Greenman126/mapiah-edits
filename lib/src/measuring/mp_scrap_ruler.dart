// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';

/// A straight measurement on a scrap, in the cave.
class MPScrapMeasurement {
  static const double _degreesPerRadian = 180 / math.pi;
  static const double _fullTurn = 360;

  /// To the right and up on the map, in the unit of the ruler: to the east and
  /// to the north in a plan, along the section and up in an elevation.
  final Offset vector;

  const MPScrapMeasurement(this.vector);

  double get length => vector.distance;

  /// In degrees from the north, clockwise: from 0 up to, but not, 360.
  double get bearing {
    final double degrees = math.atan2(vector.dx, vector.dy) * _degreesPerRadian;

    return (degrees < 0) ? (degrees + _fullTurn) : degrees;
  }

  /// In degrees above the horizon, negative below it.
  double get inclination =>
      math.atan2(vector.dy, vector.dx.abs()) * _degreesPerRadian;
}

/// Turns distances on the drawing of a scrap into distances in the cave, as
/// its `-scale` and `-flip` options say.
class MPScrapRuler {
  static const int _twoPointScaleLength = 8;

  /// Null in a scrap without a scale, which is measured in points.
  final THLengthUnitType? unit;

  final THProjectionModeType projectionMode;

  /// Whether the scale also says how the drawing is turned. Otherwise, the
  /// north is taken to be up.
  final bool isTurnKnown;

  /// The scale times the cosine and the sine of the turn of the drawing.
  final double _a;
  final double _b;

  final THOptionChoicesFlipType _flip;

  const MPScrapRuler._({
    required this.unit,
    required this.projectionMode,
    required this.isTurnKnown,
    required double a,
    required double b,
    required THOptionChoicesFlipType flip,
  }) : _a = a,
       _b = b,
       _flip = flip;

  factory MPScrapRuler.of(THScrap scrap) {
    final THCommandOption? scale = scrap.getOption(
      THCommandOptionType.scrapScale,
    );
    final THCommandOption? flip = scrap.getOption(THCommandOptionType.flip);
    final bool hasScale = scale is THScrapScaleCommandOption;
    final List<double> numbers = hasScale
        ? <double>[for (final part in scale.numericSpecifications) part.value]
        : const <double>[];
    double a = hasScale ? scale.lengthUnitsPerPoint : 1;
    double b = 0;

    if (numbers.length == _twoPointScaleLength) {
      final Offset drawn = Offset(
        numbers[2] - numbers[0],
        numbers[3] - numbers[1],
      );
      final Offset real = Offset(
        numbers[6] - numbers[4],
        numbers[7] - numbers[5],
      );
      final double square = drawn.distanceSquared;

      a = ((real.dx * drawn.dx) + (real.dy * drawn.dy)) / square;
      b = ((real.dy * drawn.dx) - (real.dx * drawn.dy)) / square;
    }

    return MPScrapRuler._(
      unit: hasScale ? scale.unitPart.unit : null,
      projectionMode: MPCommandOptionAux.getScrapProjectionMode(scrap),
      isTurnKnown: numbers.length == _twoPointScaleLength,
      a: a,
      b: b,
      flip: (flip is THFlipCommandOption)
          ? flip.choice
          : THOptionChoicesFlipType.none,
    );
  }

  bool get isPlan => projectionMode == THProjectionModeType.plan;

  /// How long a distance of 1 of the drawing is.
  double get lengthPerPoint => math.sqrt((_a * _a) + (_b * _b));

  MPScrapMeasurement measure(Offset from, Offset to) {
    final Offset drawn = to - from;
    final double x = (_a * drawn.dx) - (_b * drawn.dy);
    final double y = (_b * drawn.dx) + (_a * drawn.dy);

    return MPScrapMeasurement(
      Offset(
        (_flip == THOptionChoicesFlipType.horizontal) ? -x : x,
        (_flip == THOptionChoicesFlipType.vertical) ? -y : y,
      ),
    );
  }
}
