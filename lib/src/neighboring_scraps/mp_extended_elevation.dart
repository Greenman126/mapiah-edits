// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:mapiah/src/neighboring_scraps/mp_space_vector.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';

/// What the `extend` lines say of an arrow or a station.
class _Extend {
  MPSurveyExtendDirection? direction;

  double? ratio;

  bool isStart = false;

  bool isIgnored = false;

  /// The stations one must come from for the arrow to be ignored.
  final Set<int> ignoredFrom = <int>{};
}

/// Where the stations are along the extended elevation: the way Therion
/// unfolds the shots into a flat surface (`thdb1d::process_xelev`). A station
/// can be in more than one place, as a loop opens there, so each end of each
/// shot has its own.
class MPExtendedElevation {
  static const int _right = 1;

  static const int _left = -1;

  final MPStationNetwork _network;

  final List<double> _stationPlaces;

  final List<double> _shotStarts;

  final List<double> _shotEnds;

  /// Of each arrow, by [_arrowIndex].
  late final List<_Extend> _arrowExtends = List<_Extend>.generate(
    _network.shots.length * 2,
    (int _) => _Extend(),
  );

  late final List<_Extend> _stationExtends = List<_Extend>.generate(
    _network.stationCount,
    (int _) => _Extend(),
  );

  /// Of each shot, as its own direction.
  late final List<MPSurveyExtendDirection?> _shotDirections =
      <MPSurveyExtendDirection?>[
        for (final ({int from, int to, MPSurveyShot shot}) shot
            in _network.shots)
          shot.shot.extendDirection,
      ];

  late final List<double?> _shotRatios = <double?>[
    for (final ({int from, int to, MPSurveyShot shot}) shot in _network.shots)
      shot.shot.extendRatio,
  ];

  late final List<bool> _isShotIgnored = <bool>[
    for (final ({int from, int to, MPSurveyShot shot}) shot in _network.shots)
      shot.shot.isIgnoredInExtended,
  ];

  MPExtendedElevation._(this._network)
    : _stationPlaces = List<double>.filled(_network.stationCount, 0),
      _shotStarts = List<double>.filled(_network.shots.length, 0),
      _shotEnds = List<double>.filled(_network.shots.length, 0);

  factory MPExtendedElevation.unfold(MPStationNetwork network) {
    final MPExtendedElevation elevation = MPExtendedElevation._(network);

    network.measures.extendLines.forEach(elevation._applyExtendLine);
    elevation._unfold();

    return elevation;
  }

  /// Where [station] was first placed.
  double placeOf(int station) => _stationPlaces[station];

  /// Where the station [arrow] leaves from is, for its shot.
  double placeAtStartOf(MPStationArrow arrow) => arrow.isReversed
      ? _shotEnds[arrow.shotIndex]
      : _shotStarts[arrow.shotIndex];

  static int _arrowIndex(MPStationArrow arrow) =>
      (arrow.shotIndex * 2) + (arrow.isReversed ? 1 : 0);

  static int _oppositeIndex(MPStationArrow arrow) =>
      (arrow.shotIndex * 2) + (arrow.isReversed ? 0 : 1);

  void _applyExtendLine(MPSurveyExtend line) {
    final int? from = _network.stationNumber(line.from);
    final int? to = (line.to == null) ? null : _network.stationNumber(line.to!);

    if (from == null) {
      return;
    }

    if (line.to == null) {
      _applyToStation(line, from);
    } else if (to != null) {
      final MPStationArrow? arrow = _network.arrows[from]
          .where((MPStationArrow arrow) => arrow.end == to)
          .firstOrNull;

      if (arrow != null) {
        _applyToArrow(line, arrow);
      }
    }
  }

  void _applyToStation(MPSurveyExtend line, int station) {
    final _Extend extend = _stationExtends[station];

    extend
      ..direction = line.direction ?? extend.direction
      ..ratio = line.ratio ?? extend.ratio
      ..isStart = extend.isStart || line.isStart;

    if (line.isIgnored) {
      for (final MPStationArrow arrow in _network.arrows[station]) {
        _isShotIgnored[arrow.shotIndex] = true;
        _arrowExtends[_arrowIndex(arrow)].isIgnored = true;
      }
    } else if (line.isBreak) {
      for (final MPStationArrow arrow in _network.arrows[station]) {
        _arrowExtends[_arrowIndex(arrow)].isIgnored = true;
      }
    }
  }

  void _applyToArrow(MPSurveyExtend line, MPStationArrow arrow) {
    final _Extend extend = _arrowExtends[_arrowIndex(arrow)];
    final int? before = (line.before == null)
        ? null
        : _network.stationNumber(line.before!);

    extend.isStart = extend.isStart || line.isStart;

    if (line.isIgnored) {
      if (before != null) {
        extend.ignoredFrom.add(before);
      } else {
        extend.isIgnored = true;
      }

      _isShotIgnored[arrow.shotIndex] = true;
    } else if (line.isBreak) {
      extend.isIgnored = true;
    }

    if (line.ratio != null) {
      _shotRatios[arrow.shotIndex] = line.ratio;
    }

    final MPSurveyExtendDirection? direction = line.direction;

    if (direction == null) {
      return;
    }

    extend.direction = direction;
    _shotDirections[arrow.shotIndex] = arrow.isReversed
        ? _opposite(direction)
        : direction;

    if (direction == MPSurveyExtendDirection.vertical) {
      _arrowExtends[_oppositeIndex(arrow)].direction = direction;
    }
  }

  static MPSurveyExtendDirection _opposite(MPSurveyExtendDirection direction) =>
      switch (direction) {
        MPSurveyExtendDirection.left => MPSurveyExtendDirection.right,
        MPSurveyExtendDirection.right => MPSurveyExtendDirection.left,
        _ => direction,
      };

  void _unfold() {
    final _ExtendedElevationWalk walk = _ExtendedElevationWalk(this);

    /// Each part of the cave is walked once, so this is bounded by its shots.
    for (
      MPStationArrow? start = walk.nextStart();
      start != null;
      start = walk.nextStart()
    ) {
      walk.walkFrom(start);
    }
  }
}

/// One walk through all the shots of a cave, which places them.
class _ExtendedElevationWalk {
  final MPExtendedElevation elevation;

  final MPStationNetwork network;

  final List<bool> _isWalked;

  /// Of each station: where it was last placed, or null while it isn't, and
  /// the side and the ratio its next shots start with.
  final List<double?> _places;

  final List<int> _sides;

  final List<double> _ratios;

  /// Of each station: the arrow it was last left by, as a place in its
  /// arrows, or null to begin with its first one.
  final List<int?> _lastArrows;

  /// Of each station: the arrow to go back by, and the ones for later, as
  /// one can be in a station more than once.
  final List<MPStationArrow?> _backArrows;

  late final List<List<MPStationArrow>> _laterBackArrows =
      List<List<MPStationArrow>>.generate(
        network.stationCount,
        (int _) => <MPStationArrow>[],
      );

  /// Whether only ignored shots are left.
  bool _walksIgnored = false;

  _ExtendedElevationWalk(this.elevation)
    : network = elevation._network,
      _isWalked = List<bool>.filled(elevation._network.shots.length, false),
      _places = List<double?>.filled(elevation._network.stationCount, null),
      _sides = List<int>.filled(
        elevation._network.stationCount,
        MPExtendedElevation._right,
      ),
      _ratios = List<double>.filled(elevation._network.stationCount, 1),
      _lastArrows = List<int?>.filled(elevation._network.stationCount, null),
      _backArrows = List<MPStationArrow?>.filled(
        elevation._network.stationCount,
        null,
      ) {
    _scanTree();
  }

  /// Walks through all the shots as Therion does before, to find the loops
  /// (`thdb1d::process_tree`): it leaves some stations with an arrow they
  /// were last left by, which changes the order here.
  void _scanTree() {
    final List<bool> isFound = List<bool>.filled(network.shots.length, false);
    final List<bool> isAttached = List<bool>.filled(
      network.stationCount,
      false,
    );
    int left = network.shots.length;

    while (left > 0) {
      int? station = _scanStart(isAttached);

      while ((station != null) && (left > 0)) {
        isAttached[station] = true;

        final List<MPStationArrow> arrows = network.arrows[station];
        int index = (_lastArrows[station] ?? -1) + 1;

        while ((index < arrows.length) && isFound[arrows[index].shotIndex]) {
          index++;
        }

        if (index == arrows.length) {
          _lastArrows[station] = null;
          station = _backArrows[station]?.end;

          continue;
        }

        final MPStationArrow arrow = arrows[index];

        _lastArrows[station] = index;
        isFound[arrow.shotIndex] = true;
        left--;

        if (!isAttached[arrow.end]) {
          _backArrows[arrow.end] = arrow.opposite;
          station = arrow.end;
        }
      }
    }
  }

  /// The first station with shots not yet attached, or the first one of them
  /// with coordinates.
  int? _scanStart(List<bool> isAttached) {
    int? first;

    for (int station = 0; station < isAttached.length; station++) {
      if (isAttached[station] || network.arrows[station].isEmpty) {
        continue;
      }

      first ??= station;

      if (network.fixedNumbers.contains(station)) {
        return station;
      }
    }

    return first;
  }

  Iterable<MPStationArrow> get _unwalkedArrows sync* {
    for (int index = 0; index < network.shots.length; index++) {
      if (_isWalked[index]) {
        continue;
      }

      final ({int from, int to, MPSurveyShot shot}) shot = network.shots[index];

      yield MPStationArrow(
        shotIndex: index,
        start: shot.from,
        end: shot.to,
        isReversed: false,
      );
      yield MPStationArrow(
        shotIndex: index,
        start: shot.to,
        end: shot.from,
        isReversed: true,
      );
    }
  }

  /// How good [arrow] is to start from, as Therion ranks them.
  int _rankOf(MPStationArrow arrow) {
    if (elevation._isShotIgnored[arrow.shotIndex]) {
      return 0;
    }
    if (_places[arrow.start] != null) {
      return 6;
    }
    if (elevation
        ._arrowExtends[MPExtendedElevation._arrowIndex(arrow)]
        .isStart) {
      return 5;
    }
    if (elevation._stationExtends[arrow.start].isStart) {
      return 4;
    }
    if (_entrances.contains(arrow.start)) {
      return 3;
    }

    return (network.arrows[arrow.start].length == 1) ? 2 : 1;
  }

  late final Set<int> _entrances = network.measures.entrances
      .map(network.stationNumber)
      .nonNulls
      .toSet();

  double _heightOf(int station) =>
      (network.positions.of(station) ?? MPSpaceVector.zero).z;

  /// The best arrow to start from among the shots left, the highest one of
  /// those as good; null when none is left.
  MPStationArrow? nextStart() {
    MPStationArrow? best;
    int bestRank = 0;

    for (final MPStationArrow arrow in _unwalkedArrows) {
      final int rank = _rankOf(arrow);

      if ((best == null) ||
          (rank > bestRank) ||
          ((rank == bestRank) &&
              (_heightOf(arrow.start) > _heightOf(best.start)))) {
        best = arrow;
        bestRank = rank;
      }
    }

    _walksIgnored = (bestRank == 0);

    return best;
  }

  /// Places all the shots that can be reached from [first], going as far as
  /// possible before going back.
  void walkFrom(MPStationArrow first) {
    final int start = first.start;

    if (_places[start] == null) {
      final _Extend extend = elevation._stationExtends[start];

      _sides[start] = switch (extend.direction) {
        MPSurveyExtendDirection.left ||
        MPSurveyExtendDirection.reverse => MPExtendedElevation._left,
        MPSurveyExtendDirection.vertical => 0,
        _ => MPExtendedElevation._right,
      };
      _ratios[start] = extend.ratio ?? 1;
    }

    _backArrows[start] = null;
    _lastArrows[start] = network.arrows[start].indexWhere(
      (MPStationArrow arrow) => arrow.shotIndex == first.shotIndex,
    );

    MPStationArrow? next = first;
    int station = start;

    while (true) {
      if (next != null) {
        _place(next, _places[station] ?? 0);
        station = next.end;
        _pushBackArrow(station, next.opposite);
      } else {
        final MPStationArrow? back = _popBackArrow(station);

        if (back == null) {
          break;
        }

        station = back.end;
      }

      next = _nextFrom(station);
    }
  }

  void _pushBackArrow(int station, MPStationArrow arrow) {
    if (_backArrows[station] != null) {
      _laterBackArrows[station].add(arrow);
    }

    _backArrows[station] = arrow;
  }

  /// The arrow to go back by from [station]. As in Therion, one can get the
  /// same one twice: the walk ends in any case, as each one it adds is taken
  /// at most twice.
  MPStationArrow? _popBackArrow(int station) {
    final MPStationArrow? arrow = _backArrows[station];
    final List<MPStationArrow> later = _laterBackArrows[station];

    _backArrows[station] = later.isEmpty ? null : later.removeLast();

    return arrow;
  }

  /// The next arrow to follow from [station].
  MPStationArrow? _nextFrom(int station) {
    final List<MPStationArrow> arrows = network.arrows[station];
    final int first = _lastArrows[station] ?? 0;
    final int? previous = _backArrows[station]?.end;

    for (int count = 0; count < arrows.length; count++) {
      final int index = (first + count) % arrows.length;
      final MPStationArrow arrow = arrows[index];
      final _Extend extend =
          elevation._arrowExtends[MPExtendedElevation._arrowIndex(arrow)];

      if (!_isWalked[arrow.shotIndex] &&
          (_walksIgnored ||
              (!extend.isIgnored && !extend.ignoredFrom.contains(previous)))) {
        _lastArrows[station] = index;

        return arrow;
      }
    }

    _lastArrows[station] = null;

    return null;
  }

  int _sideOf(MPStationArrow arrow, int side) {
    final MPSurveyExtendDirection? own = elevation
        ._arrowExtends[MPExtendedElevation._arrowIndex(arrow)]
        .direction;
    final MPSurveyExtendDirection? shotDirection =
        elevation._shotDirections[arrow.shotIndex];
    final bool isOwn = (own != null) && (own != MPSurveyExtendDirection.normal);

    return switch (isOwn
        ? own
        : (((shotDirection != null) && arrow.isReversed)
              ? MPExtendedElevation._opposite(shotDirection)
              : shotDirection)) {
      MPSurveyExtendDirection.left => MPExtendedElevation._left,
      MPSurveyExtendDirection.right => MPExtendedElevation._right,
      MPSurveyExtendDirection.reverse => -side,
      MPSurveyExtendDirection.vertical => 0,
      _ => side,
    };
  }

  /// Places the shot of [arrow], which starts at [place].
  void _place(MPStationArrow arrow, double place) {
    final _Extend endExtend = elevation._stationExtends[arrow.end];
    final MPSurveyShot shot = network.shots[arrow.shotIndex].shot;
    final int side = switch (endExtend.direction) {
      MPSurveyExtendDirection.left => MPExtendedElevation._left,
      MPSurveyExtendDirection.right => MPExtendedElevation._right,
      MPSurveyExtendDirection.reverse => -_sides[arrow.start],
      MPSurveyExtendDirection.vertical => 0,
      _ => _sides[arrow.start],
    };
    final double ratio = endExtend.ratio ?? _ratios[arrow.start];
    final double length = shot.isSplay
        ? 0
        : math.sqrt((shot.dx * shot.dx) + (shot.dy * shot.dy));
    final double end =
        place +
        (_sideOf(arrow, side) *
            length *
            (elevation._shotRatios[arrow.shotIndex] ?? ratio));

    _isWalked[arrow.shotIndex] = true;
    _sides[arrow.end] = side;
    _ratios[arrow.end] = ratio;
    elevation._shotStarts[arrow.shotIndex] = arrow.isReversed ? end : place;
    elevation._shotEnds[arrow.shotIndex] = arrow.isReversed ? place : end;

    if (_places[arrow.end] == null) {
      elevation._stationPlaces[arrow.end] = end;
    }

    _places[arrow.end] = end;
  }
}
