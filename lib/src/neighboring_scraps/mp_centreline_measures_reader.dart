// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:mapiah/src/auxiliary/th_centreline_commands.dart';
import 'package:mapiah/src/auxiliary/th_station_index_aux.dart';
import 'package:mapiah/src/elements/th_data/th_centreline.dart';
import 'package:mapiah/src/mp_file_read_write/grammar_utils.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';

/// The quantities a centreline's data can have, with the names Therion knows
/// them by (`thdataleg.h`).
enum _Reading {
  altitude(<String>['altitude', 'dz']),
  backBearing(<String>['backbearing', 'backcompass']),
  backGradient(<String>['backclino', 'backgradient']),
  backLength(<String>['backlength', 'backtape']),
  bearing(<String>['bearing', 'compass']),
  counter(<String>['count', 'counter']),
  depth(<String>['depth']),
  depthChange(<String>['depthchange']),
  direction(<String>['direction']),
  down(<String>['down', 'floor']),
  easting(<String>['dx', 'easting']),
  from(<String>['from']),
  fromCounter(<String>['fromcount', 'fromcounter']),
  fromDepth(<String>['fromdepth']),
  gradient(<String>['clino', 'gradient']),
  ignoreAll(<String>['ignoreall']),
  left(<String>['left']),
  length(<String>['length', 'tape']),
  newline(<String>['newline']),
  northing(<String>['dy', 'northing']),
  other(<String>[]),
  position(<String>['position']),
  right(<String>['right']),
  station(<String>['station']),
  to(<String>['to']),
  toCounter(<String>['tocount', 'tocounter']),
  toDepth(<String>['todepth']),
  up(<String>['ceiling', 'up']),
  x(<String>['x']),
  y(<String>['y']),
  z(<String>['z']);

  final List<String> words;

  const _Reading(this.words);

  static final Map<String, _Reading> _byWord = <String, _Reading>{
    for (final _Reading reading in values)
      for (final String word in reading.words) word: reading,
  };

  static _Reading of(String word) => _byWord[word.toLowerCase()] ?? other;

  /// The quantity whose units, calibration and precision this one has.
  _Reading get quantity => switch (this) {
    backBearing => bearing,
    backGradient => gradient,
    backLength => length,
    fromCounter || toCounter => counter,
    fromDepth || toDepth || depthChange => depth,
    _ => this,
  };

  bool get isAngle => (quantity == bearing) || (quantity == gradient);

  /// Whether it is how far a wall, the roof or the floor is.
  bool get isDimension => switch (this) {
    left || right || up || down => true,
    _ => false,
  };
}

/// How a centreline's data lines say the shots.
enum _Style {
  cartesian,
  cylpolar,
  dimensions,
  diving,
  normal,
  nosurvey;

  static _Style of(String word) => switch (word.toLowerCase()) {
    'cartesian' => cartesian,
    'cylpolar' => cylpolar,
    'dimensions' => dimensions,
    'diving' => diving,
    'nosurvey' => nosurvey,
    _ => normal,
  };
}

/// What the readings of one quantity are multiplied by, after the zero error
/// is taken from them.
class _Conversion {
  final double zeroError;

  final double scale;

  final double unit;

  /// Whether the readings are a gradient in percent.
  final bool isPercent;

  const _Conversion({
    this.zeroError = 0,
    this.scale = 1,
    this.unit = 1,
    this.isPercent = false,
  });

  double apply(double reading) {
    final double value = (reading - zeroError) * scale * unit;

    return isPercent
        ? (math.atan(value / _CentrelineReader.percent) *
              _CentrelineReader.degreesPerRadian)
        : value;
  }
}

/// The settings that `group` saves and `endgroup` restores.
class _Settings {
  _Style style = _Style.normal;

  List<_Reading> order = <_Reading>[
    _Reading.from,
    _Reading.to,
    _Reading.length,
    _Reading.bearing,
    _Reading.gradient,
  ];

  Map<_Reading, _Conversion> conversions = <_Reading, _Conversion>{};

  MPSurveyPrecision precision = MPSurveyPrecision.survexDefault;

  /// In degrees; null without one of its own.
  double? declination;

  String? cs;

  bool isSplay = false;

  bool infersEquates = false;

  MPSurveyExtendDirection? extendDirection;

  double? extendRatio;

  bool isIgnoredInExtended = false;

  _Settings();

  _Settings copy() => _Settings()
    ..style = style
    ..order = order
    ..conversions = Map<_Reading, _Conversion>.of(conversions)
    ..precision = precision
    ..declination = declination
    ..cs = cs
    ..isSplay = isSplay
    ..infersEquates = infersEquates
    ..extendDirection = extendDirection
    ..extendRatio = extendRatio
    ..isIgnoredInExtended = isIgnoredInExtended;
}

/// The readings of one turn of the data order: a shot, or a station of
/// interleaved data with the shot after it.
class _ShotReadings {
  final _Settings settings;

  final Map<_Reading, double> values = <_Reading, double>{};

  final Map<_Reading, String> stations = <_Reading, String>{};

  /// The dimensions of the passage at the first station of the shot, or at
  /// the station of interleaved data.
  final Map<_Reading, double> dimensions = <_Reading, double>{};

  /// Those at the second station, that only a pair such as `[1.5 2]` gives.
  final Map<_Reading, double> endDimensions = <_Reading, double>{};

  bool isBackwards = false;

  _ShotReadings(_Settings settings) : settings = settings.copy();
}

/// Reads the shots of the centrelines, which the station index leaves out,
/// as Therion does (`thdata.cxx` and `thdb1d::scan_data`).
class MPCentrelineMeasuresReader {
  const MPCentrelineMeasuresReader._();

  /// Adds to [measures] what [centreline] measures. The names of its stations
  /// are read in the surveys [namespace], nearest first.
  /// [surveyDeclination], in degrees, is the one of the surveys around it.
  static void read({
    required THCentreline centreline,
    required List<String> namespace,
    required MPSurveyMeasures measures,
    double? surveyDeclination,
  }) {
    final _CentrelineReader reader = _CentrelineReader(
      namespace: namespace,
      measures: measures,
      surveyDeclination: surveyDeclination,
    );
    final List<String> lines = centreline.rawDataLines;
    int index = 0;

    reader.readHeader(centreline.headerOptions);

    while (index < lines.length) {
      String line = lines[index];

      while (GrammarUtils.isContinuedLine(line) &&
          ((index + 1) < lines.length)) {
        index++;
        line = GrammarUtils.joinContinuedLine(line, lines[index]);
      }

      reader.readLine(line);
      index++;
    }

    reader.endRun();
  }

  /// The single declination, in degrees, the `-declination` option of the
  /// survey line [line] gives, or null. Of the ones given by date, the first
  /// one is used.
  static double? declinationOfSurveyLine(String line) {
    final List<String> words = GrammarUtils.lineWords(line);
    final int index = words.indexWhere(
      (String word) => word.toLowerCase() == '-declination',
    );

    if ((index < 0) || ((index + 1) >= words.length)) {
      return null;
    }

    final List<String> values = words[index + 1]
        .replaceAll('[', ' ')
        .replaceAll(']', ' ')
        .trim()
        .split(RegExp(r'\s+'));
    final int valueIndex = values.length.isEven ? 0 : 1;

    if (values.length < 2) {
      return null;
    }

    final double? value = double.tryParse(values[valueIndex]);

    return (value == null)
        ? null
        : value * (_CentrelineReader.angleUnitOf(values.last) ?? 1);
  }
}

class _CentrelineReader {
  static const double percent = 100;

  static const double degreesPerRadian = 180 / math.pi;

  static const double _halfTurn = 180;

  static const double _fullTurn = 360;

  static const double _quarterTurn = 90;

  /// From this one on, a gradient is one below the horizon, read on a full
  /// circle.
  static const double _firstFullCircleGradient = 269.99999;

  static const double _sixty = 60;

  static const String _extendBreak = 'break';

  static const String _extendIgnore = 'ignore';

  static const String _extendStart = 'start';

  static const Set<String> _anonymousStations = <String>{'.', '-'};

  /// In metres.
  static const Map<String, double> _lengthUnits = <String, double>{
    'm': 1,
    'meter': 1,
    'meters': 1,
    'metre': 1,
    'metres': 1,
    'cm': 0.01,
    'centimeter': 0.01,
    'centimeters': 0.01,
    'centimetre': 0.01,
    'centimetres': 0.01,
    'metric': 1,
    'mm': 0.001,
    'millimeter': 0.001,
    'millimeters': 0.001,
    'millimetre': 0.001,
    'millimetres': 0.001,
    'ft': 0.3048,
    'feet': 0.3048,
    'feets': 0.3048,
    'foot': 0.3048,
    'in': 0.0254,
    'inch': 0.0254,
    'inches': 0.0254,
    'yd': 0.9144,
    'yard': 0.9144,
    'yards': 0.9144,
  };

  /// In degrees.
  static const Map<String, double> _angleUnits = <String, double>{
    'deg': 1,
    'degree': 1,
    'degrees': 1,
    'min': 1 / _sixty,
    'minute': 1 / _sixty,
    'minutes': 1 / _sixty,
    'grad': 0.9,
    'grads': 0.9,
    'mil': 0.9,
    'mils': 0.9,
  };

  static const Set<String> _percentUnits = <String>{'percent', 'percentage'};

  static int _anonymousCount = 0;

  final List<String> namespace;

  final MPSurveyMeasures measures;

  final double? surveyDeclination;

  final List<_Settings> _groups = <_Settings>[];

  _Settings _settings = _Settings();

  /// The place in the data order of the next reading.
  int _position = 0;

  _ShotReadings? _current;

  /// The last station of interleaved data, with the shot after it.
  _ShotReadings? _previous;

  String _prefix = '';

  String _suffix = '';

  bool _isInComment = false;

  _CentrelineReader({
    required this.namespace,
    required this.measures,
    required this.surveyDeclination,
  });

  static double? angleUnitOf(String word) => _angleUnits[word.toLowerCase()];

  /// Reads the options of the `centreline` line itself.
  void readHeader(String headerOptions) {
    final List<String> words = GrammarUtils.splitArguments(headerOptions);

    for (int index = 0; index < words.length; index++) {
      final int valuesLeft = words.length - index - 1;

      if ((words[index] == '-station-names') && (valuesLeft >= 2)) {
        _setStationNames(words.sublist(index + 1));
      } else if ((words[index] == '-cs') && (valuesLeft >= 1)) {
        _settings.cs = GrammarUtils.argumentValue(words[index + 1]);
      }
    }
  }

  void readLine(String line) {
    final List<String> words = GrammarUtils.lineWords(line);

    if (words.isEmpty) {
      return;
    }

    final String keyword = words.first.toLowerCase();

    if (_isInComment) {
      _isInComment = (keyword != 'endcomment');
    } else if (keyword == 'comment') {
      _isInComment = true;
    } else if (thCentrelineCommands.contains(keyword)) {
      _readCommand(keyword, words.sublist(1));
    } else {
      _readData(words);
    }
  }

  void _readCommand(String keyword, List<String> arguments) {
    switch (keyword) {
      case 'break':
        endRun();
      case 'endgroup' when _groups.isNotEmpty:
        endRun();
        _settings = _groups.removeLast();
      case 'group':
        _groups.add(_settings);
        _settings = _settings.copy();
      case _ when arguments.isEmpty:
        break;
      case 'calibrate':
        _setCalibration(arguments);
      case 'cs':
        _settings.cs = GrammarUtils.argumentValue(arguments.first);
      case 'data':
        endRun();
        _settings
          ..style = _Style.of(arguments.first)
          ..order = arguments.skip(1).map(_Reading.of).toList();
      case 'declination':
        _setDeclination(arguments);
      case 'equate':
        measures.equates.add(arguments.map(_stationName).toList());
      case 'extend':
        _setExtend(arguments);
      case 'fix':
        _addFix(arguments);
      case 'flags':
        _setFlags(arguments);
      case 'infer':
        if (arguments.first.toLowerCase() == 'equates') {
          _settings.infersEquates = (arguments.last.toLowerCase() == 'on');
        }
      case 'sd':
        _setPrecision(arguments);
      case 'station':
        _readStation(arguments);
      case 'station-names' when arguments.length >= 2:
        _setStationNames(arguments);
      case 'units':
        _setUnits(arguments);
    }
  }

  void _setStationNames(List<String> arguments) {
    _prefix = GrammarUtils.argumentValue(arguments[0]);
    _suffix = GrammarUtils.argumentValue(arguments[1]);
  }

  String _stationName(String word) => THStationIndexAux.fullName(
    '$_prefix${GrammarUtils.argumentValue(word)}$_suffix',
    namespace,
  );

  /// The number of quantities at the start of [arguments], whose last one
  /// can't be a quantity.
  static int _quantityCount(List<String> arguments) {
    final int count = arguments
        .take(arguments.length - 1)
        .takeWhile((String word) => _Reading.of(word) != _Reading.other)
        .length;

    return count;
  }

  /// The quantities [reading] stands for in `units` and `calibrate`.
  static List<_Reading> _quantitiesOf(_Reading reading) =>
      (reading == _Reading.position)
      ? const <_Reading>[_Reading.x, _Reading.y, _Reading.z]
      : <_Reading>[reading.quantity];

  void _setCalibration(List<String> arguments) {
    final int count = _quantityCount(arguments);
    final List<double?> numbers = arguments
        .skip(count)
        .map(double.tryParse)
        .toList();

    /// The calibrations given as a table of points aren't read.
    if (numbers.contains(null) || (numbers.length > 2)) {
      return;
    }

    for (final _Reading reading
        in arguments.take(count).map(_Reading.of).expand(_quantitiesOf)) {
      final _Conversion old =
          _settings.conversions[reading] ?? const _Conversion();

      _settings.conversions[reading] = _Conversion(
        zeroError: numbers.first!,
        scale: (numbers.length > 1) ? numbers[1]! : 1,
        unit: old.unit,
        isPercent: old.isPercent,
      );
    }
  }

  void _setUnits(List<String> arguments) {
    final int count = _quantityCount(arguments);
    final String unitWord = arguments.last.toLowerCase();
    final double factor = ((count + 2) == arguments.length)
        ? (double.tryParse(arguments[count]) ?? 1)
        : 1;

    for (final _Reading reading
        in arguments.take(count).map(_Reading.of).expand(_quantitiesOf)) {
      final double? unit = reading.isAngle
          ? _angleUnits[unitWord]
          : _lengthUnits[unitWord];
      final bool isPercent =
          reading.isAngle && _percentUnits.contains(unitWord);
      final _Conversion old =
          _settings.conversions[reading] ?? const _Conversion();

      if ((unit != null) || isPercent) {
        _settings.conversions[reading] = _Conversion(
          zeroError: old.zeroError,
          scale: old.scale,
          unit: factor * (unit ?? 1),
          isPercent: isPercent,
        );
      }
    }
  }

  void _setPrecision(List<String> arguments) {
    final int count = _quantityCount(arguments);

    if (arguments.length < (count + 2)) {
      return;
    }

    final double? value = double.tryParse(arguments[count]);
    final String unitWord = arguments[count + 1].toLowerCase();
    final double? length =
        (value == null) || !_lengthUnits.containsKey(unitWord)
        ? null
        : value * _lengthUnits[unitWord]!;
    final double? angle = (value == null) || !_angleUnits.containsKey(unitWord)
        ? null
        : value * _angleUnits[unitWord]! / degreesPerRadian;

    for (final _Reading reading in arguments.take(count).map(_Reading.of)) {
      _settings.precision = switch (reading) {
        _Reading.length => _settings.precision.copyWith(length: length),
        _Reading.bearing => _settings.precision.copyWith(bearing: angle),
        _Reading.gradient => _settings.precision.copyWith(gradient: angle),
        _ => _settings.precision,
      };
    }
  }

  void _setDeclination(List<String> arguments) {
    final double? value = double.tryParse(arguments.first);

    _settings.declination = (value == null)
        ? null
        : value *
              ((arguments.length > 1) ? (angleUnitOf(arguments[1]) ?? 1) : 1);
  }

  void _setFlags(List<String> arguments) {
    bool isOn = true;

    for (final String argument in arguments) {
      switch (argument.toLowerCase()) {
        case 'not':
          isOn = false;
        case 'splay':
          _settings.isSplay = isOn;
          isOn = true;
        default:
          isOn = true;
      }
    }
  }

  void _readStation(List<String> arguments) {
    final int index = arguments.indexWhere(
      (String word) => word.toLowerCase() == 'entrance',
    );

    if ((index > 0) && (arguments[index - 1].toLowerCase() != 'not')) {
      measures.entrances.add(_stationName(arguments.first));
    }
  }

  void _setExtend(List<String> arguments) {
    final String word = arguments.first.toLowerCase();
    final double? percentage = double.tryParse(word);
    final double? ratio = (percentage == null) ? null : percentage / percent;
    final MPSurveyExtendDirection? direction = MPSurveyExtendDirection.values
        .where((MPSurveyExtendDirection direction) => direction.name == word)
        .firstOrNull;
    final List<String> stations = arguments.skip(1).map(_stationName).toList();

    if (stations.isEmpty) {
      _settings
        ..extendRatio = ratio ?? _settings.extendRatio
        ..extendDirection = direction ?? _settings.extendDirection
        ..isIgnoredInExtended =
            _settings.isIgnoredInExtended || (word == _extendIgnore);

      return;
    }

    final bool hasBefore = (stations.length > 2);

    measures.extendLines.add(
      MPSurveyExtend(
        from: stations[hasBefore ? 1 : 0],
        to: (stations.length > 1) ? stations.last : null,
        before: hasBefore ? stations.first : null,
        direction: direction,
        ratio: ratio,
        isStart: word == _extendStart,
        isIgnored: word == _extendIgnore,
        isBreak: word == _extendBreak,
      ),
    );
  }

  void _addFix(List<String> arguments) {
    if (arguments.length < 4) {
      return;
    }

    double? coordinate(int index, _Reading reading) {
      final double? value = double.tryParse(arguments[index]);
      final bool isConverted =
          (_settings.cs == null) || (reading == _Reading.z);

      return ((value == null) || !isConverted)
          ? value
          : (_settings.conversions[reading]?.apply(value) ?? value);
    }

    final double? x = coordinate(1, _Reading.x);
    final double? y = coordinate(2, _Reading.y);
    final double? z = coordinate(3, _Reading.z);

    if ((x != null) && (y != null) && (z != null)) {
      measures.fixes.add(
        MPSurveyFix(
          station: _stationName(arguments.first),
          x: x,
          y: y,
          z: z,
          cs: _settings.cs,
        ),
      );
    }
  }

  bool get _isInterleaved => _settings.order.contains(_Reading.station);

  /// Reads a data line, whose words are the next readings of the order. A
  /// `newline` in it ends the line, and the next one goes on from there.
  void _readData(List<String> words) {
    final List<_Reading> order = _settings.order;

    final _ShotReadings readings = (_position == 0)
        ? _ShotReadings(_settings)
        : (_current ??= _ShotReadings(_settings));
    int wordIndex = 0;

    _current = readings;

    while (_position < order.length) {
      final _Reading reading = order[_position];

      if (reading == _Reading.newline) {
        _position++;

        if (_position < order.length) {
          return;
        }

        break;
      }

      if ((reading == _Reading.ignoreAll) || (wordIndex >= words.length)) {
        break;
      }

      _readWord(readings, reading, words[wordIndex]);
      wordIndex++;
      _position++;
    }

    _position = 0;
    _endTurn();
  }

  void _readWord(_ShotReadings readings, _Reading reading, String word) {
    switch (reading) {
      case _Reading.station || _Reading.from || _Reading.to:
        readings.stations[reading] =
            _anonymousStations.contains(GrammarUtils.argumentValue(word))
            ? '${MPSurveyShot.splayEndPrefix}${_anonymousCount++}'
            : _stationName(word);
      case _Reading.direction:
        readings.isBackwards = (word.toLowerCase() == 'b');
      case _Reading.other:
        break;
      case _Reading.left || _Reading.right || _Reading.up || _Reading.down:
        _readDimension(readings, reading, word);
      default:
        final double? value = _valueOf(word, isAngle: reading.isAngle);

        if (value != null) {
          readings.values[reading] = value.isInfinite
              ? (value.sign * _quarterTurn)
              : (_settings.conversions[reading.quantity]?.apply(value) ??
                    value);
        }
    }
  }

  /// One left out, or below 0, isn't known.
  void _readDimension(_ShotReadings readings, _Reading reading, String word) {
    final List<String> words = GrammarUtils.argumentValue(word)
        .trim()
        .split(RegExp(r'\s+'));

    for (final (int index, Map<_Reading, double> dimensions)
        in <Map<_Reading, double>>[
          readings.dimensions,
          readings.endDimensions,
        ].indexed) {
      final double? value = (index < words.length)
          ? double.tryParse(words[index])
          : null;

      if ((value != null) && value.isFinite && (value >= 0)) {
        dimensions[reading] =
            _settings.conversions[reading]?.apply(value) ?? value;
      }
    }
  }

  void _addDimensions(
    Map<_Reading, double> dimensions, {
    required String station,
    String? ahead,
    String? behind,
  }) {
    if (dimensions.isEmpty) {
      return;
    }

    measures.dimensions.add(
      MPSurveyDimensions(
        station: station,
        ahead: ahead,
        behind: behind,
        left: dimensions[_Reading.left],
        right: dimensions[_Reading.right],
        up: dimensions[_Reading.up],
        down: dimensions[_Reading.down],
      ),
    );
  }

  /// The number [word] stands for; infinite for `up` and `down`, null for a
  /// reading left out. An angle may have minutes and seconds, `12:30:15`.
  static double? _valueOf(String word, {required bool isAngle}) {
    switch (word.toLowerCase()) {
      case 'up':
        return double.infinity;
      case 'down':
        return double.negativeInfinity;
    }

    final List<double?> parts = (isAngle ? word.split(':') : <String>[word])
        .map(double.tryParse)
        .toList();

    if (parts.contains(null)) {
      return null;
    }

    double value = 0;

    for (final double? part in parts.reversed) {
      value = part!.abs() + (value / _sixty);
    }

    return word.startsWith('-') ? -value : value;
  }

  /// Uses the readings of the turn of the data order that has just ended.
  void _endTurn() {
    final _ShotReadings? readings = _current;

    _current = null;

    if (readings == null) {
      return;
    }

    if (_isInterleaved) {
      _addStationDimensions(readings);

      if (readings.settings.style == _Style.dimensions) {
        return;
      }

      _addInterleavedShotTo(readings);
      _previous = readings;

      return;
    }

    final String? from = readings.stations[_Reading.from];
    final String? to = readings.stations[_Reading.to];

    if ((from != null) && (to != null)) {
      final bool isSplay = _isSplay(readings, from, to);

      if (!isSplay) {
        _addDimensions(readings.dimensions, station: from, ahead: to);
        _addDimensions(readings.endDimensions, station: to, behind: from);
      }

      _addShot(readings, from, to);
    }
  }

  /// Those of a station of interleaved data, which come before its shot.
  void _addStationDimensions(_ShotReadings readings) {
    final String? station = readings.stations[_Reading.station];

    if (station != null) {
      _addDimensions(
        readings.dimensions,
        station: station,
        behind: (readings.settings.style == _Style.dimensions)
            ? null
            : _previous?.stations[_Reading.station],
      );
    }
  }

  /// The shot from the previous station to the one of [readings].
  void _addInterleavedShotTo(_ShotReadings readings) {
    final _ShotReadings? previous = _previous;
    final String? from = previous?.stations[_Reading.station];
    final String? to = readings.stations[_Reading.station];

    if ((previous == null) || (from == null) || (to == null)) {
      return;
    }

    for (final (_Reading reading, _Reading fromReading, _Reading toReading)
        in const <(_Reading, _Reading, _Reading)>[
          (_Reading.counter, _Reading.fromCounter, _Reading.toCounter),
          (_Reading.depth, _Reading.fromDepth, _Reading.toDepth),
        ]) {
      final double? fromValue = previous.values[reading];
      final double? toValue = readings.values[reading];

      if ((fromValue != null) && (toValue != null)) {
        previous.values[fromReading] = fromValue;
        previous.values[toReading] = toValue;
      }
    }

    _addShot(previous, from, to);
  }

  /// Ends a run of interleaved data: the next station isn't joined to the
  /// last one. The last line of a run may have only a station.
  void endRun() {
    _position = 0;

    if ((_current != null) && _isInterleaved) {
      _addStationDimensions(_current!);
      _addInterleavedShotTo(_current!);
    }

    _current = null;
    _previous = null;
  }

  void _addShot(_ShotReadings readings, String from, String to) {
    final _Settings settings = readings.settings;
    final (double, double, double)? vector = (settings.style == _Style.nosurvey)
        ? (0, 0, 0)
        : _vectorOf(readings);

    if (vector == null) {
      return;
    }

    final (double dx, double dy, double dz) = vector;

    if (settings.infersEquates && (dx == 0) && (dy == 0) && (dz == 0)) {
      measures.equates.add(<String>[from, to]);

      return;
    }

    measures.shots.add(
      MPSurveyShot(
        from: from,
        to: to,
        dx: dx,
        dy: dy,
        dz: dz,
        precision: settings.precision,
        isUnsurveyed: settings.style == _Style.nosurvey,
        isSplay: _isSplay(readings, from, to),
        extendDirection: settings.extendDirection,
        extendRatio: settings.extendRatio,
        isIgnoredInExtended: settings.isIgnoredInExtended,
      ),
    );
  }

  static bool _isSplay(_ShotReadings readings, String from, String to) =>
      readings.settings.isSplay ||
      from.startsWith(MPSurveyShot.splayEndPrefix) ||
      to.startsWith(MPSurveyShot.splayEndPrefix);

  /// East, north and up, or null when a reading it needs is missing.
  (double, double, double)? _vectorOf(_ShotReadings readings) {
    final Map<_Reading, double> values = readings.values;
    final double sign = readings.isBackwards ? -1 : 1;

    if (readings.settings.style == _Style.cartesian) {
      return _withDeclination(
        readings,
        sign * (values[_Reading.easting] ?? 0),
        sign * (values[_Reading.northing] ?? 0),
        sign * (values[_Reading.altitude] ?? 0),
      );
    }

    final double? length = _lengthOf(values);

    if (length == null) {
      return null;
    }

    final (
      double horizontal,
      double vertical,
    ) = switch (readings.settings.style) {
      _Style.diving => _divingParts(length, _depthChangeOf(values)),
      _Style.cylpolar => (length, _depthChangeOf(values)),
      _ => _normalParts(length, _gradientOf(values)),
    };
    final double bearing = _bearingOf(values) / degreesPerRadian;

    return _withDeclination(
      readings,
      sign * horizontal * math.sin(bearing),
      sign * horizontal * math.cos(bearing),
      sign * vertical,
    );
  }

  (double, double, double) _withDeclination(
    _ShotReadings readings,
    double dx,
    double dy,
    double dz,
  ) {
    final double declination =
        (readings.settings.declination ?? surveyDeclination ?? 0) /
        degreesPerRadian;
    final double cosine = math.cos(declination);
    final double sine = math.sin(declination);

    return ((cosine * dx) + (sine * dy), (cosine * dy) - (sine * dx), dz);
  }

  static (double, double) _normalParts(double length, double gradient) {
    final double angle = gradient / degreesPerRadian;

    return (length * math.cos(angle), length * math.sin(angle));
  }

  static (double, double) _divingParts(double length, double depthChange) => (
    math.sqrt(math.max(0, (length * length) - (depthChange * depthChange))),
    depthChange,
  );

  static double? _lengthOf(Map<_Reading, double> values) {
    final double? fromCounter = values[_Reading.fromCounter];
    final double? toCounter = values[_Reading.toCounter];
    final double? length =
        values[_Reading.length] ??
        (((fromCounter == null) || (toCounter == null))
            ? null
            : (toCounter - fromCounter));
    final double? backLength = values[_Reading.backLength];

    return ((length == null) || (backLength == null))
        ? (length ?? backLength)
        : ((length + backLength) / 2);
  }

  static double _depthChangeOf(Map<_Reading, double> values) =>
      values[_Reading.depthChange] ??
      ((values[_Reading.toDepth] ?? 0) - (values[_Reading.fromDepth] ?? 0));

  /// The gradient; the middle one with a backwards reading. 0 without any.
  static double _gradientOf(Map<_Reading, double> values) {
    final double? read = values[_Reading.gradient];
    final double? gradient =
        ((read != null) && (read >= _firstFullCircleGradient))
        ? (read - _fullTurn)
        : read;
    final double? backGradient = values[_Reading.backGradient];

    if (backGradient == null) {
      return gradient ?? 0;
    }

    return (gradient == null) ? -backGradient : ((gradient - backGradient) / 2);
  }

  /// The bearing; the middle one with a backwards reading. 0 without any.
  static double _bearingOf(Map<_Reading, double> values) {
    final double? bearing = values[_Reading.bearing];
    final double? backBearing = values[_Reading.backBearing];

    if (backBearing == null) {
      return bearing ?? 0;
    }

    final double turned = backBearing - _halfTurn;

    if (bearing == null) {
      return turned;
    }

    final double a = bearing / degreesPerRadian;
    final double b = turned / degreesPerRadian;

    return math.atan2(math.sin(a) + math.sin(b), math.cos(a) + math.cos(b)) *
        degreesPerRadian;
  }
}
