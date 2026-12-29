// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda

/// The direction in which a shot, or the shots after a station, are drawn in
/// the extended elevation.
enum MPSurveyExtendDirection { normal, reverse, left, right, vertical }

/// The standard deviations of a shot's readings: metres for the lengths,
/// radians for the angles.
class MPSurveyPrecision {
  /// The ones Survex, which Therion uses to close the loops, starts with.
  static const MPSurveyPrecision survexDefault = MPSurveyPrecision(
    length: 0.05,
    bearing: 0.00872664625997165,
    gradient: 0.00872664625997165,
  );

  final double length;

  final double bearing;

  final double gradient;

  const MPSurveyPrecision({
    required this.length,
    required this.bearing,
    required this.gradient,
  });

  MPSurveyPrecision copyWith({
    double? length,
    double? bearing,
    double? gradient,
  }) => MPSurveyPrecision(
    length: length ?? this.length,
    bearing: bearing ?? this.bearing,
    gradient: gradient ?? this.gradient,
  );
}

/// One shot, from a station to another, as Therion computes it from its
/// readings: in metres, with the calibrations, the back readings and the
/// declination applied.
class MPSurveyShot {
  /// What starts the name of the end of a splay shot.
  static const String splayEndPrefix = '\u0000';

  /// The full names of its stations, such as `1@upper.cave`. The end of a
  /// splay shot has a name of its own, which no station can have.
  final String from;

  final String to;

  /// To the east, to the north and up.
  final double dx;

  final double dy;

  final double dz;

  final MPSurveyPrecision precision;

  /// Whether it says only that there is a way between its stations.
  final bool isUnsurveyed;

  final bool isSplay;

  final MPSurveyExtendDirection? extendDirection;

  /// How much of its length it has in the extended elevation, or null when
  /// the centreline doesn't say.
  final double? extendRatio;

  final bool isIgnoredInExtended;

  const MPSurveyShot({
    required this.from,
    required this.to,
    required this.dx,
    required this.dy,
    required this.dz,
    this.precision = MPSurveyPrecision.survexDefault,
    this.isUnsurveyed = false,
    this.isSplay = false,
    this.extendDirection,
    this.extendRatio,
    this.isIgnoredInExtended = false,
  });
}

/// How far the walls, the roof and the floor are from a station, in metres.
/// The ones not measured are null.
class MPSurveyDimensions {
  /// Full names, as in [MPSurveyShot].
  final String station;

  /// Left and right are those of who goes to this station, when it isn't
  /// null, or else of who comes from [behind]. Without any of them, the shots
  /// of the station say the way.
  final String? ahead;

  final String? behind;

  final double? left;

  final double? right;

  final double? up;

  final double? down;

  const MPSurveyDimensions({
    required this.station,
    this.ahead,
    this.behind,
    this.left,
    this.right,
    this.up,
    this.down,
  });
}

/// A `fix` line.
class MPSurveyFix {
  final String station;

  final double x;

  final double y;

  final double z;

  /// The coordinate system its coordinates are in, or null without one.
  final String? cs;

  const MPSurveyFix({
    required this.station,
    required this.x,
    required this.y,
    required this.z,
    this.cs,
  });
}

/// An `extend` line about a station or a shot.
class MPSurveyExtend {
  final MPSurveyExtendDirection? direction;

  final double? ratio;

  final bool isStart;

  final bool isIgnored;

  /// Whether the elevation doesn't go on from there, but only if nothing
  /// else is left.
  final bool isBreak;

  final String from;

  /// The other station of the shot it is about, or null when it is about the
  /// station [from].
  final String? to;

  /// The station one must come from for the shot to be ignored.
  final String? before;

  const MPSurveyExtend({
    required this.from,
    this.to,
    this.before,
    this.direction,
    this.ratio,
    this.isStart = false,
    this.isIgnored = false,
    this.isBreak = false,
  });
}

/// All that the centrelines of a project measure.
class MPSurveyMeasures {
  final List<MPSurveyShot> shots = <MPSurveyShot>[];

  final List<MPSurveyDimensions> dimensions = <MPSurveyDimensions>[];

  final List<MPSurveyFix> fixes = <MPSurveyFix>[];

  /// The full names of the stations of each `equate` line.
  final List<List<String>> equates = <List<String>>[];

  final List<MPSurveyExtend> extendLines = <MPSurveyExtend>[];

  /// The stations flagged as entrances.
  final Set<String> entrances = <String>{};
}
