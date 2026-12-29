// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_position.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';
import 'package:mapiah/src/neighboring_scraps/mp_space_vector.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';

/// A wall that the measurements of the survey suggest, in the coordinates of
/// the drawing, with the passage on its left, as Therion needs it.
class MPSuggestedWall {
  /// The last one is the first one again when it is closed.
  final List<Offset> points;

  final bool isClosed;

  /// Whether it goes around a pillar.
  final bool isInner;

  const MPSuggestedWall({
    required this.points,
    required this.isClosed,
    required this.isInner,
  });

  /// The two control points of the curve that goes from each point to the
  /// next one, so that the wall has no corners and no loops.
  List<(Offset, Offset)> get controlPoints {
    final int partCount = points.length - 1;

    Offset pointAt(int index) => isClosed
        ? points[index % partCount]
        : points[index.clamp(0, partCount)];

    Offset tangentAt(int index) {
      final Offset chord =
          pointAt(index + 1) -
          pointAt(isClosed ? (index - 1 + partCount) : (index - 1));

      return (chord == Offset.zero) ? Offset.zero : (chord / chord.distance);
    }

    return <(Offset, Offset)>[
      for (int index = 0; index < partCount; index++)
        () {
          final double reach = (points[index + 1] - points[index]).distance / 3;
          final Offset start = tangentAt(index);
          final Offset end = tangentAt(index + 1);

          return (
            points[index] + (start * reach),
            points[index + 1] - (end * reach),
          );
        }(),
    ];
  }
}

/// The walls of a scrap as its survey measured them: by the distances to the
/// left and the right, or up and down in an elevation, and by the splay
/// shots. They are a first draft to draw over.
class MPWallSuggestion {
  final List<MPSuggestedWall> walls;

  /// The stations of the scrap that the survey places.
  final int stationCount;

  /// Those of them with distances or splay shots to use.
  final int measuredStationCount;

  /// Whether the scrap already has some wall.
  final bool hasWalls;

  const MPWallSuggestion({
    required this.walls,
    required this.stationCount,
    required this.measuredStationCount,
    required this.hasWalls,
  });

  factory MPWallSuggestion.of(MPScrapSketch sketch, MPStationNetwork network) =>
      _WallFinder(MPScrapPosition.of(sketch, network), network).suggestion;
}

/// A shot between two stations of the scrap, seen from one of them.
typedef _Leg = ({int from, int to, double angle});

/// The dimensions of a station, with the way in which they were read.
typedef _Dimensions = ({MPSurveyDimensions dimensions, double? forward});

/// What the walk along the walls finds at a turn from a leg to the next one.
class _Turn {
  final _Leg back;

  final _Leg next;

  /// Counterclockwise from [back] to [next]: the side of the wall.
  final double sweep;

  /// Where the wall is, for who comes, at the station and for who leaves.
  final List<Offset> before = <Offset>[];

  final List<Offset> beside = <Offset>[];

  final List<Offset> after = <Offset>[];

  /// The place in [beside] where the wall is open, or null.
  int? openAt;

  _Turn({required this.back, required this.next, required this.sweep});

  bool get isDeadEnd => back == next;

  bool get isEmpty => before.isEmpty && beside.isEmpty && after.isEmpty;

  double angleAt(double part) => back.angle + (sweep * part);
}

/// Walks around the stations and shots of a scrap as around the edges of a
/// flat drawing, always with them on the left, and gathers the wall points on
/// the way. It works in metres, turned as the map.
class _WallFinder {
  /// A splay shot that leaves the plane of the drawing by more than this says
  /// where the roof or the floor is, not the wall.
  static final double _flatPart = math.cos(math.pi / 4);

  /// Two shots closer than this in direction hit the same place.
  static const double _sameDirection = math.pi / 18;

  static const double _fullTurn = 2 * math.pi;

  static const double _quarterTurn = math.pi / 2;

  /// In a sharp bend, the wall isn't farther from the station than this times
  /// the distance to it.
  static const double _longestReach = 1.5;

  /// How far to each side of the way ahead a splay shot closes a dead end.
  static const double _aheadAngle = math.pi / 3;

  final MPScrapPosition position;

  final MPStationNetwork network;

  /// Where each station is drawn, on the map.
  final Map<int, Offset> _places = <int, Offset>{};

  late final Map<int, List<_Leg>> _legs = _newLegs();

  late final Map<int, List<Offset>> _splays = _newSplays();

  late final Map<int, List<_Dimensions>> _dimensions = _newDimensions();

  _WallFinder(this.position, this.network) {
    for (final MPPlacedStation station in position.stations) {
      _places[station.number] = position.similarity.apply(
        station.station.position,
      );
    }
  }

  bool get _isPlan =>
      position.sketch.projectionMode == THProjectionModeType.plan;

  MPWallSuggestion get suggestion {
    final int measuredCount = _places.keys.where(_isMeasured).length;

    return MPWallSuggestion(
      walls: (measuredCount == 0) ? const <MPSuggestedWall>[] : _newWalls(),
      stationCount: _places.length,
      measuredStationCount: measuredCount,
      hasWalls: position.sketch.lines.values.any(
        (MPSketchLine line) => line.outline == THOptionChoicesOutlineType.out,
      ),
    );
  }

  bool _isMeasured(int station) =>
      (_splays[station]?.isNotEmpty ?? false) ||
      (_dimensions[station] ?? const <_Dimensions>[]).any(
        (_Dimensions one) => _isPlan
            ? (one.forward != null) &&
                  ((one.dimensions.left ?? one.dimensions.right) != null)
            : ((one.dimensions.up ?? one.dimensions.down) != null),
      );

  /// The part of [vector] in the plane of the drawing, or null for the
  /// extended elevation, where it isn't known.
  Offset _flatten(MPSpaceVector vector) =>
      switch (position.sketch.projectionMode) {
        THProjectionModeType.elevation => Offset(
          (vector.x * math.cos(position.sketch.elevationAngle)) -
              (vector.y * math.sin(position.sketch.elevationAngle)),
          vector.z,
        ),

        /// The side to which such a shot goes isn't known.
        THProjectionModeType.extended => Offset(0, vector.z),
        _ => Offset(vector.x, vector.y),
      };

  Map<int, List<_Leg>> _newLegs() {
    final Map<int, List<_Leg>> legs = <int, List<_Leg>>{};

    for (final MapEntry<int, Offset> station in _places.entries) {
      final Set<int> ends = <int>{
        for (final MPStationArrow arrow in network.arrows[station.key])
          if (!network.shots[arrow.shotIndex].shot.isSplay &&
              _places.containsKey(arrow.end) &&
              (_places[arrow.end] != station.value))
            arrow.end,
      };

      legs[station.key] = <_Leg>[
        for (final int end in ends)
          (
            from: station.key,
            to: end,
            angle: _turnOf((_places[end]! - station.value).direction),
          ),
      ]..sort((_Leg a, _Leg b) => a.angle.compareTo(b.angle));
    }

    return legs;
  }

  Map<int, List<Offset>> _newSplays() {
    final Map<int, List<Offset>> splays = <int, List<Offset>>{};

    for (final int station in _places.keys) {
      final List<Offset> ends = <Offset>[];

      for (final MPStationArrow arrow in network.arrows[station]) {
        final MPSurveyShot shot = network.shots[arrow.shotIndex].shot;

        if (!shot.isSplay || _places.containsKey(arrow.end)) {
          continue;
        }

        final MPSpaceVector vector = MPSpaceVector(shot.dx, shot.dy, shot.dz);
        final Offset flat = _flatten(arrow.isReversed ? -vector : vector);

        if ((flat != Offset.zero) &&
            (flat.distance >= (math.sqrt(vector.dot(vector)) * _flatPart))) {
          ends.add(flat);
        }
      }

      splays[station] = ends;
    }

    return splays;
  }

  Map<int, List<_Dimensions>> _newDimensions() {
    final Map<int, List<_Dimensions>> dimensions = <int, List<_Dimensions>>{};

    for (final MPSurveyDimensions one in network.measures.dimensions) {
      final int? station = network.stationNumber(one.station);

      if ((station != null) && _places.containsKey(station)) {
        (dimensions[station] ??= <_Dimensions>[]).add((
          dimensions: one,
          forward: _forwardOf(one, station),
        ));
      }
    }

    return dimensions;
  }

  /// The way in which the dimensions [one] of [station] were read, for its
  /// left and right.
  double? _forwardOf(MPSurveyDimensions one, int station) {
    final double? ahead = _directionTo(one.ahead, station);

    if (ahead != null) {
      return ahead;
    }

    final double? behind = _directionTo(one.behind, station);

    if (behind != null) {
      return behind + math.pi;
    }

    /// The first shot of the file is the last arrow.
    for (final MPStationArrow arrow in network.arrows[station].reversed) {
      final double? direction = network.shots[arrow.shotIndex].shot.isSplay
          ? null
          : _directionBetween(station, arrow.end);

      if (direction != null) {
        return arrow.isReversed ? (direction + math.pi) : direction;
      }
    }

    return null;
  }

  double? _directionTo(String? name, int station) {
    final int? other = (name == null) ? null : network.stationNumber(name);

    return (other == null) ? null : _directionBetween(station, other);
  }

  /// By the drawing when it has both stations, or else by the survey.
  double? _directionBetween(int station, int other) {
    final Offset? otherPlace = _places[other];
    Offset? way;

    if (otherPlace != null) {
      way = otherPlace - _places[station]!;
    } else {
      final MPSpaceVector? start = network.positions.of(station);
      final MPSpaceVector? end = network.positions.of(other);

      way = ((start == null) || (end == null)) ? null : _flatten(end - start);
    }

    return ((way == null) || (way == Offset.zero)) ? null : way.direction;
  }

  /// From 0 to a full turn.
  static double _turnOf(double angle) => angle % _fullTurn;

  List<MPSuggestedWall> _newWalls() {
    final Set<(int, int)> walked = <(int, int)>{};
    final List<MPSuggestedWall> walls = <MPSuggestedWall>[];

    for (final MapEntry<int, List<_Leg>> station in _legs.entries) {
      if (station.value.isEmpty) {
        final MPSuggestedWall? wall = _wallAround(station.key);

        if (wall != null) {
          walls.add(wall);
        }
      }

      for (final _Leg leg in station.value) {
        if (!walked.contains((leg.from, leg.to))) {
          walls.addAll(_wallsAlong(_walkFrom(leg, walked)));
        }
      }
    }

    return walls;
  }

  /// The wall around a station without shots to others of the scrap, when its
  /// splay shots go all around it.
  MPSuggestedWall? _wallAround(int station) {
    final List<Offset> ends = _withoutRepeated(
      _splays[station]!.toList()..sort(
        (Offset a, Offset b) =>
            _turnOf(a.direction).compareTo(_turnOf(b.direction)),
      ),
    );

    for (int index = 0; index < ends.length; index++) {
      final double gap = _turnOf(
        ends[(index + 1) % ends.length].direction - ends[index].direction,
      );

      if (gap > math.pi) {
        return null;
      }
    }

    return (ends.length < 3)
        ? null
        : _closedWall(<Offset>[
            for (final Offset end in ends) _places[station]! + end,
          ], isInner: false);
  }

  /// The turns found going along [first], and at each station along the next
  /// leg counterclockwise, until it is back.
  List<_Turn> _walkFrom(_Leg first, Set<(int, int)> walked) {
    final List<_Turn> turns = <_Turn>[];
    _Leg leg = first;

    while (walked.add((leg.from, leg.to))) {
      final List<_Leg> legs = _legs[leg.to]!;
      final int backIndex = legs.indexWhere((_Leg one) => one.to == leg.from);
      final _Leg back = legs[backIndex];
      final _Leg next = legs[(backIndex + 1) % legs.length];
      final double sweep = _turnOf(next.angle - back.angle);

      turns.add(
        _Turn(
          back: back,
          next: next,
          sweep: (back == next) ? _fullTurn : sweep,
        ),
      );
      leg = next;
    }

    return turns;
  }

  List<MPSuggestedWall> _wallsAlong(List<_Turn> turns) {
    turns.forEach(_measureTurn);
    _guessEmptyTurns(turns);

    /// A dead end is open unless something was measured ahead: the passage
    /// goes on in another scrap, or outside.
    final int firstOpen = turns.indexWhere((_Turn turn) => turn.openAt != null);

    if (firstOpen < 0) {
      final List<Offset> points = <Offset>[
        for (int index = 0; index < turns.length; index++) ...<Offset>[
          ...turns[index].beside,
          ..._pointsAlong(turns[index], turns[(index + 1) % turns.length]),
        ],
      ];
      final double legsArea = _doubleAreaOf(<Offset>[
        for (final _Turn turn in turns) _places[turn.back.from]!,
      ]);

      /// Around a pillar, the walk has the legs around it clockwise.
      final MPSuggestedWall? wall = ((legsArea < 0) && !_isPillar(turns))
          ? null
          : _closedWall(points, isInner: legsArea < 0);

      return <MPSuggestedWall>[?wall];
    }

    final List<MPSuggestedWall> walls = <MPSuggestedWall>[];
    List<Offset> points = <Offset>[];

    void endWall() {
      final MPSuggestedWall? wall = _openWall(points);

      if (wall != null) {
        walls.add(wall);
      }

      points = <Offset>[];
    }

    for (int step = 0; step < turns.length; step++) {
      final _Turn turn = turns[(firstOpen + step) % turns.length];
      final _Turn next = turns[(firstOpen + step + 1) % turns.length];

      final int openAt = turn.openAt ?? 0;

      points.addAll(turn.beside.take(openAt));

      if (turn.openAt != null) {
        endWall();
      }

      points.addAll(turn.beside.skip(openAt));

      points.addAll(_pointsAlong(turn, next));
    }

    points.addAll(turns[firstOpen].beside.take(turns[firstOpen].openAt!));
    endWall();

    return walls;
  }

  /// Whether the walls inside a loop go the same way as its legs. If not,
  /// they meet and cross: there isn't any pillar.
  bool _isPillar(List<_Turn> turns) {
    final List<Offset> middles = <Offset>[
      for (final _Turn turn in turns)
        () {
          final List<Offset> points = <Offset>[
            ...turn.before,
            ...turn.beside,
            ...turn.after,
          ];

          return points.reduce((Offset a, Offset b) => a + b) /
              points.length.toDouble();
        }(),
    ];

    return turns.indexed.every(((int, _Turn) one) {
      final (int index, _Turn turn) = one;
      final Offset wall = middles[(index + 1) % turns.length] - middles[index];
      final Offset leg = _places[turn.next.to]! - _places[turn.next.from]!;

      return ((wall.dx * leg.dx) + (wall.dy * leg.dy)) > 0;
    });
  }

  /// The points beside the leg from [turn] to [next], in the order in which
  /// one passes them.
  List<Offset> _pointsAlong(_Turn turn, _Turn next) {
    final Offset start = _places[turn.next.from]!;
    final Offset way = _places[turn.next.to]! - start;

    double along(Offset point) =>
        ((point.dx - start.dx) * way.dx) + ((point.dy - start.dy) * way.dy);

    return <Offset>[...turn.after, ...next.before]
      ..sort((Offset a, Offset b) => along(a).compareTo(along(b)));
  }

  /// Finds the wall points of [turn] by what was measured at its station.
  void _measureTurn(_Turn turn) {
    final int station = turn.back.from;
    final Offset place = _places[station]!;
    final List<Offset> splays = _withoutRepeated(
      <Offset>[
        for (final Offset splay in _splays[station]!)
          if (_isInside(turn, splay)) splay,
      ]..sort(
        (Offset a, Offset b) =>
            _turnOf(a.direction - turn.back.angle)
                .compareTo(_turnOf(b.direction - turn.back.angle)),
      ),
    );
    final double side = math.min(turn.sweep / 2, _quarterTurn);

    if (turn.isDeadEnd) {
      _measureDeadEnd(turn, splays);

      return;
    }

    if (splays.isNotEmpty) {
      _addSplays(turn, splays, place, side: side);

      return;
    }

    final double? distance = _distanceOf(turn, turn.angleAt(0.5));

    if (_isPlan) {
      if (distance != null) {
        turn.beside.add(place + _reachOf(turn, distance));
      }

      return;
    }

    for (final double angle in <double>[_quarterTurn, -_quarterTurn]) {
      final double? vertical = _distanceOf(turn, angle);

      if ((vertical != null) && _isInside(turn, Offset.fromDirection(angle))) {
        turn.beside.add(place + Offset.fromDirection(angle, vertical));
      }
    }
  }

  /// The wall goes on ahead only where splay shots found it.
  void _measureDeadEnd(_Turn turn, List<Offset> splays) {
    if (!_isMeasured(turn.back.from)) {
      return;
    }

    final Offset place = _places[turn.back.from]!;
    const double side = _quarterTurn - _sameDirection;

    _addSplays(turn, splays, place, side: side);

    double turnOf(Offset point) =>
        _turnOf((point - place).direction - turn.back.angle);

    /// On each side, what was measured there, or else where the wall may be.
    List<Offset> besideOf({required bool isFirst}) {
      final double angle = isFirst ? _quarterTurn : -_quarterTurn;
      final List<Offset> found = <Offset>[
        for (final Offset point in turn.beside)
          if (isFirst
              ? (turnOf(point) <= (math.pi - _aheadAngle))
              : (turnOf(point) >= (math.pi + _aheadAngle)))
            point,
      ];
      final bool isKnown =
          found.isNotEmpty || (isFirst ? turn.before : turn.after).isNotEmpty;
      final double? distance = _distanceOf(turn, turn.back.angle + angle);

      return (isKnown && (distance == null)) || found.isNotEmpty
          ? found
          : <Offset>[
              place +
                  Offset.fromDirection(
                    turn.back.angle + angle,
                    distance ?? _usualDistance,
                  ),
            ];
    }

    final List<Offset> first = besideOf(isFirst: true);
    final List<Offset> last = besideOf(isFirst: false);
    final List<Offset> ahead = <Offset>[
      for (final Offset point in turn.beside)
        if ((turnOf(point) - math.pi).abs() < _aheadAngle) point,
    ];

    turn.beside
      ..clear()
      ..addAll(first)
      ..addAll(ahead)
      ..addAll(last);
    turn.openAt = ahead.isEmpty ? first.length : null;
  }

  static double _angleBetween(double a, double b) {
    final double turn = _turnOf(a - b);

    return math.min(turn, _fullTurn - turn);
  }

  void _addSplays(
    _Turn turn,
    List<Offset> splays,
    Offset place, {
    required double side,
  }) {
    for (final Offset splay in splays) {
      final double angle = _turnOf(splay.direction - turn.back.angle);

      if (angle < side) {
        turn.before.add(place + splay);
      } else if (angle > (turn.sweep - side)) {
        turn.after.add(place + splay);
      } else {
        turn.beside.add(place + splay);
      }
    }
  }

  /// Whether [offset] goes to the side of the wall of [turn], and not along
  /// one of its legs.
  static bool _isInside(_Turn turn, Offset offset) {
    final double angle = _turnOf(offset.direction - turn.back.angle);

    return (angle > _sameDirection) && (angle < (turn.sweep - _sameDirection));
  }

  /// On the middle direction of [turn], as far as needed for the wall to be
  /// at [distance] from both legs.
  static Offset _reachOf(_Turn turn, double distance) {
    final double reach = math.min(
      1 / math.max(math.sin(turn.sweep / 2), 1 / _longestReach),
      _longestReach,
    );

    return Offset.fromDirection(turn.angleAt(0.5), distance * reach);
  }

  /// How far the wall was measured in the direction [angle]: by the
  /// dimensions read along one of the legs of [turn] if there are some.
  double? _distanceOf(_Turn turn, double angle) {
    final List<_Dimensions> all =
        _dimensions[turn.back.from] ?? const <_Dimensions>[];
    final Iterable<_Dimensions> ofLegs = all.where(
      (_Dimensions one) =>
          (one.forward != null) &&
          <double>[turn.back.angle, turn.next.angle].any(
            (double leg) =>
                math.sin(_angleBetween(one.forward!, leg)).abs() <
                math.sin(_sameDirection),
          ),
    );
    final List<double> distances = _distancesTo(angle, ofLegs);

    return _meanOf(distances.isEmpty ? _distancesTo(angle, all) : distances);
  }

  List<double> _distancesTo(double angle, Iterable<_Dimensions> readings) =>
      <double>[
        for (final _Dimensions one in readings)
          if (_isPlan)
            if (one.forward case final double forward)
              ?((math.sin(angle - forward) > 0)
                  ? one.dimensions.left
                  : one.dimensions.right),
        for (final _Dimensions one in readings)
          if (!_isPlan && (math.sin(angle).abs() >= _flatPart))
            ?((math.sin(angle) > 0) ? one.dimensions.up : one.dimensions.down),
      ];

  static double? _meanOf(List<double> values) => values.isEmpty
      ? null
      : (values.reduce((double a, double b) => a + b) / values.length);

  /// The mean of all the distances measured in the scrap, for where there
  /// isn't any near.
  late final double _usualDistance =
      _meanOf(<double>[
        for (final int station in _places.keys) ...<double>[
          for (final Offset splay in _splays[station]!) splay.distance,
          for (final _Dimensions one
              in _dimensions[station] ?? const <_Dimensions>[])
            ...(_isPlan
                ? <double>[?one.dimensions.left, ?one.dimensions.right]
                : <double>[?one.dimensions.up, ?one.dimensions.down]),
        ],
      ]) ??
      0;

  /// Where nothing was measured, the wall is as far as it is on average at
  /// the nearest turns before and after with measurements.
  void _guessEmptyTurns(List<_Turn> turns) {
    final List<double?> distances = <double?>[
      for (final _Turn turn in turns)
        turn.isEmpty
            ? null
            : _meanOf(<double>[
                for (final Offset point in <Offset>[
                  ...turn.before,
                  ...turn.beside,
                  ...turn.after,
                ])
                  (point - _places[turn.back.from]!).distance,
              ]),
    ];

    double? nearest(int index, int step) {
      for (int count = 1; count < turns.length; count++) {
        final double? distance =
            distances[(index + (count * step)) % turns.length];

        if (distance != null) {
          return distance;
        }
      }

      return null;
    }

    for (final (int index, _Turn turn) in turns.indexed) {
      if (!turn.isEmpty) {
        continue;
      }

      if (turn.isDeadEnd) {
        turn.openAt = 1;
      }

      final Offset place = _places[turn.back.from]!;
      final double distance =
          _meanOf(<double>[?nearest(index, -1), ?nearest(index, 1)]) ??
          _usualDistance;

      turn.beside.addAll(
        turn.isDeadEnd
            ? <Offset>[
                for (final double angle in <double>[
                  _quarterTurn,
                  -_quarterTurn,
                ])
                  place +
                      Offset.fromDirection(turn.back.angle + angle, distance),
              ]
            : <Offset>[place + _reachOf(turn, distance)],
      );
    }
  }

  /// Of the ones of [offsets], sorted by direction, that hit the same place,
  /// only the longest one.
  static List<Offset> _withoutRepeated(List<Offset> offsets) {
    final List<Offset> kept = <Offset>[];

    for (final Offset offset in offsets) {
      if (kept.isNotEmpty &&
          (_angleBetween(kept.last.direction, offset.direction) <
              _sameDirection)) {
        if (offset.distance > kept.last.distance) {
          kept.last = offset;
        }
      } else {
        kept.add(offset);
      }
    }

    return kept;
  }

  static double _doubleAreaOf(List<Offset> points) {
    double area = 0;

    for (int index = 0; index < points.length; index++) {
      final Offset point = points[index];
      final Offset next = points[(index + 1) % points.length];

      area += (point.dx * next.dy) - (next.dx * point.dy);
    }

    return area;
  }

  /// Null when it would turn inside out: the walls of the passages around a
  /// small pillar meet, so there isn't any.
  MPSuggestedWall? _closedWall(List<Offset> points, {required bool isInner}) {
    final List<Offset> clean = _withoutSame(points);

    if ((clean.length > 1) && (clean.first == clean.last)) {
      clean.removeLast();
    }

    if ((clean.length < 3) || ((_doubleAreaOf(clean) < 0) != isInner)) {
      return null;
    }

    return MPSuggestedWall(
      points: _toDrawing(<Offset>[...clean, clean.first]),
      isClosed: true,
      isInner: isInner,
    );
  }

  MPSuggestedWall? _openWall(List<Offset> points) {
    final List<Offset> clean = _withoutSame(points);

    return (clean.length < 2)
        ? null
        : MPSuggestedWall(
            points: _toDrawing(clean),
            isClosed: false,
            isInner: false,
          );
  }

  static List<Offset> _withoutSame(List<Offset> points) => <Offset>[
    for (final (int index, Offset point) in points.indexed)
      if ((index == 0) || (point != points[index - 1])) point,
  ];

  /// In a scrap drawn mirrored, the passage would be on the right.
  List<Offset> _toDrawing(List<Offset> points) {
    final MPPlaneSimilarity toDrawing = position.similarity.inverse;
    final List<Offset> drawn = points.map(toDrawing.apply).toList();

    return toDrawing.isMirrored ? drawn.reversed.toList() : drawn;
  }
}
