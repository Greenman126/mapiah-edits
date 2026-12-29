// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_adjustments_aux.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_bend.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_joins.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_position.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';

/// A scrap next to the one being drawn, and how to draw it there.
class MPNeighboringScrap {
  /// How far apart, in the drawing, the points used to see how it is turned
  /// and scaled around a point are.
  static const double _step = 0.01;

  static const double _radiansPerDegree = math.pi / 180;

  final MPScrapSketch sketch;

  /// From its own drawing to the one of the scrap being drawn.
  final Offset Function(Offset point) place;

  final bool isMirrored;

  const MPNeighboringScrap({
    required this.sketch,
    required this.place,
    required this.isMirrored,
  });

  /// How much larger it is drawn around [point] than in its own drawing.
  double scaleAt(Offset point) =>
      (place(point + const Offset(_step, 0)) -
              place(point - const Offset(_step, 0)))
          .distance /
      (_step * 2);

  /// Where something at [point] that points to [azimuth] in its own drawing,
  /// in degrees clockwise from up, points to here.
  double azimuthAt(Offset point, double azimuth) {
    final double angle = azimuth * _radiansPerDegree;
    final Offset step = Offset(math.sin(angle), math.cos(angle)) * _step;
    final Offset vector = place(point + step) - place(point - step);

    return math.atan2(vector.dx, vector.dy) / _radiansPerDegree;
  }
}

/// A place of the scrap being drawn that another scrap has too: a station or
/// a joined point.
typedef _SharedPlace = ({Offset own, Offset other});

/// Finds the scraps next to one, and where they go in its drawing.
///
/// Therion moves every scrap to the map and bends it, sharing the misfit of
/// each join between the scraps joined. Here the scrap being drawn stays as
/// it is drawn, so the neighboring ones take all the misfit: the joined
/// points and the shared stations are exactly together, as on the map.
class MPNeighboringScrapsFinder {
  /// Those of the project, in its order.
  final Map<MPScrapKey, MPScrapSketch> sketches;

  final List<MPProjectJoin> joins;

  final MPStationNetwork network;

  /// Where each scrap goes by its stations. It can be kept while the scraps
  /// and the survey stay the same.
  final Expando<MPScrapPosition> positions;

  MPNeighboringScrapsFinder({
    required this.sketches,
    required this.joins,
    required this.network,
    Expando<MPScrapPosition>? positions,
  }) : positions = positions ?? Expando<MPScrapPosition>();

  MPScrapPosition positionOf(MPScrapSketch sketch) =>
      positions[sketch] ??= MPScrapPosition.of(sketch, network);

  /// The joins of the scraps in [keys], with the ones of the same projection
  /// as [active].
  MPScrapJoins _joinsOf(Set<MPScrapKey> keys, MPScrapSketch active) {
    final Set<String> filePaths = keys
        .map((MPScrapKey key) => key.filePath)
        .toSet();

    return MPScrapJoins(
      joins: joins
          .where(
            (MPProjectJoin join) =>
                join.items.any((MPJoinItem item) => keys.contains(item.scrap)),
          )
          .toList(),
      sketches: sketches.values.where(
        (MPScrapSketch sketch) =>
            (sketch.projection == active.projection) &&
            filePaths.contains(sketch.key.filePath) &&
            (active.projectionMode != THProjectionModeType.none),
      ),
      sketchOf: (MPScrapKey key) => sketches[key],
      placeOf: (MPScrapKey key, Offset point) =>
          positionOf(sketches[key]!).apply(point),
    );
  }

  /// The scraps next to the one [key], those joined to it, with one of its
  /// stations or with a shot to one of them, and where they go.
  List<MPNeighboringScrap> neighborsOf(MPScrapKey key) {
    final MPScrapSketch? active = sketches[key];

    if (active == null) {
      return const <MPNeighboringScrap>[];
    }

    final MPScrapJoins ownJoins = _joinsOf(<MPScrapKey>{key}, active);
    final Set<MPScrapKey> joined = <MPScrapKey>{
      for (final List<MPJoinPoint> group in ownJoins.groups)
        if (group.any((MPJoinPoint point) => point.scrap == key))
          for (final MPJoinPoint point in group) point.scrap,
    };
    final Set<int> nearStations = _nearStationsOf(active);
    final List<MPScrapSketch> near = sketches.values
        .where(
          (MPScrapSketch sketch) =>
              (sketch.key != key) &&
              (sketch.projection == active.projection) &&
              (joined.contains(sketch.key) ||
                  _stationNumbersOf(sketch).any(nearStations.contains)),
        )
        .toList();

    /// The neighboring ones may be joined to others farther away, which
    /// move them.
    final MPScrapJoins joins = _joinsOf(<MPScrapKey>{
      key,
      for (final MPScrapSketch sketch in near) sketch.key,
    }, active);
    final Map<MPScrapKey, List<MPPointPair>> joinPairs = _joinPairsOf(joins);

    return near
        .map(
          (MPScrapSketch sketch) => _neighborOf(
            sketch: sketch,
            active: active,
            joins: joins,
            joinPairs: joinPairs,
          ),
        )
        .nonNulls
        .toList();
  }

  /// Where Therion puts the points of the scrap [key] on the map, joined to
  /// the others, except for what it does then to smooth the lines.
  @visibleForTesting
  Offset Function(Offset point) mapPlacesOf(MPScrapKey key) {
    final MPScrapSketch sketch = sketches[key]!;

    return _mapPlaceOf(
      positionOf(sketch),
      _joinPairsOf(_joinsOf(<MPScrapKey>{key}, sketch))[key],
    );
  }

  Iterable<int> _stationNumbersOf(MPScrapSketch sketch) => sketch.stations
      .map((MPSketchStation station) => network.stationNumber(station.name))
      .nonNulls;

  /// The stations of [sketch], and those one shot away.
  Set<int> _nearStationsOf(MPScrapSketch sketch) => <int>{
    if (sketch.projectionMode != THProjectionModeType.none)
      for (final int station in _stationNumbersOf(sketch)) ...<int>[
        station,
        for (final MPStationArrow arrow in network.arrows[station]) arrow.end,
      ],
  };

  /// Of each scrap: where each of its joined points is on the map before the
  /// joins, and where the join puts it: at the station, if one of them is
  /// one, or halfway.
  Map<MPScrapKey, List<MPPointPair>> _joinPairsOf(MPScrapJoins joins) {
    final Map<MPScrapKey, List<MPPointPair>> pairs =
        <MPScrapKey, List<MPPointPair>>{};

    for (final List<MPJoinPoint> group in joins.groups) {
      final List<Offset> places = <Offset>[
        for (final MPJoinPoint point in group)
          positionOf(sketches[point.scrap]!).apply(joins.drawnPlaceOf(point)!),
      ];
      final Offset? station = group.map(_stationPlaceOf).nonNulls.firstOrNull;
      final Offset target =
          station ??
          (places.reduce((Offset a, Offset b) => a + b) /
              places.length.toDouble());

      for (final (int index, MPJoinPoint point) in group.indexed) {
        if (_stationPlaceOf(point) == null) {
          pairs.putIfAbsent(point.scrap, () => <MPPointPair>[]).add((
            from: places[index],
            to: target,
          ));
        }
      }
    }

    return pairs;
  }

  /// Where the survey puts [point], when it is a station.
  Offset? _stationPlaceOf(MPJoinPoint point) =>
      positionOf(sketches[point.scrap]!).stations
          .where(
            (MPPlacedStation station) => station.station.mpID == point.mpID,
          )
          .firstOrNull
          ?.place;

  /// Where the points of the scrap of [position] go on the map: moved to
  /// where the joins put them, and then with its lines leveled.
  static Offset Function(Offset point) _mapPlaceOf(
    MPScrapPosition position,
    List<MPPointPair>? joinPairs,
  ) {
    final List<MPPointPair> pairs = <MPPointPair>[
      for (final MPPlacedStation station in position.stations)
        (from: position.apply(station.station.position), to: station.place),
      ...?joinPairs,
    ];
    final MPPointsShift shift = MPPointsShift(pairs);

    Offset joined(Offset point) => shift.apply(position.apply(point));

    final List<MPPointPair> adjustments = MPScrapAdjustmentsAux.of(
      position.sketch,
      joined,
    );

    if (adjustments.isEmpty) {
      return joined;
    }

    final MPPointsShift leveling = MPPointsShift(<MPPointPair>[
      for (final MPPointPair pair in pairs) (from: pair.to, to: pair.to),
      ...adjustments,
    ]);

    return (Offset point) => leveling.apply(joined(point));
  }

  MPNeighboringScrap? _neighborOf({
    required MPScrapSketch sketch,
    required MPScrapSketch active,
    required MPScrapJoins joins,
    required Map<MPScrapKey, List<MPPointPair>> joinPairs,
  }) {
    final MPScrapPosition position = positionOf(sketch);
    final MPScrapPosition activePosition = positionOf(active);
    final bool isMirrored =
        sketch.toMetres.isMirrored != active.toMetres.isMirrored;

    if (!position.isPlaced || (position.group != activePosition.group)) {
      final Offset Function(Offset point)? place = _placeBySharedPlaces(
        sketch,
        active,
        joins,
      );

      return (place == null)
          ? null
          : MPNeighboringScrap(
              sketch: sketch,
              place: place,
              isMirrored: isMirrored,
            );
    }

    final Offset Function(Offset point) mapPlace = _mapPlaceOf(
      position,
      joinPairs[sketch.key],
    );
    final Offset Function(Offset point) activeMapPlace = _mapPlaceOf(
      activePosition,
      joinPairs[active.key],
    );
    final MPPlaneSimilarity toDrawing = activePosition.similarity.inverse;

    /// What the map does to the scrap being drawn at the places it fixes,
    /// which here is taken from the neighboring ones instead.
    final MPPointsShift toOwnPlaces = MPPointsShift(<MPPointPair>[
      for (final MPPlacedStation station in activePosition.stations)
        (from: toDrawing.apply(station.place), to: station.station.position),
      for (final List<MPJoinPoint> group in joins.groups)
        for (final MPJoinPoint point in group)
          if (point.scrap == active.key)
            _fixedPlaceOf(
              joins.drawnPlaceOf(point)!,
              activeMapPlace,
              toDrawing,
            ),
    ]);

    return MPNeighboringScrap(
      sketch: sketch,
      place: (Offset point) =>
          toOwnPlaces.apply(toDrawing.apply(mapPlace(point))),
      isMirrored: isMirrored,
    );
  }

  static MPPointPair _fixedPlaceOf(
    Offset drawn,
    Offset Function(Offset point) mapPlace,
    MPPlaneSimilarity toDrawing,
  ) => (from: toDrawing.apply(mapPlace(drawn)), to: drawn);

  /// Where the points of [sketch] go when the survey doesn't say it, as when
  /// it isn't in the project: only by the stations and the joined points
  /// that both scraps have. Null without any.
  Offset Function(Offset point)? _placeBySharedPlaces(
    MPScrapSketch sketch,
    MPScrapSketch active,
    MPScrapJoins joins,
  ) {
    final List<_SharedPlace> shared = <_SharedPlace>[
      for (final MPSketchStation own in active.stations)
        for (final MPSketchStation other in sketch.stations)
          if (_isSameStation(own.name, other.name))
            (own: own.position, other: other.position),
      for (final List<MPJoinPoint> group in joins.groups)
        for (final MPJoinPoint own in group)
          for (final MPJoinPoint other in group)
            if ((own.scrap == active.key) && (other.scrap == sketch.key))
              (
                own: joins.drawnPlaceOf(own)!,
                other: joins.drawnPlaceOf(other)!,
              ),
    ];

    if (shared.isEmpty) {
      return null;
    }

    final MPPlaneSimilarity toDrawing = sketch.toMetres
        .then(
          MPPlaneSimilarity.fitting(<MPPointPair>[
            for (final _SharedPlace place in shared)
              (
                from: sketch.toMetres.apply(place.other),
                to: active.toMetres.apply(place.own),
              ),
          ]),
        )
        .then(active.toMetres.inverse);
    final MPPointsShift shift = MPPointsShift(<MPPointPair>[
      for (final _SharedPlace place in shared)
        (from: toDrawing.apply(place.other), to: place.own),
    ]);

    return (Offset point) => shift.apply(toDrawing.apply(point));
  }

  bool _isSameStation(String name, String other) {
    final int? number = network.stationNumber(name);

    return (name == other) ||
        ((number != null) && (number == network.stationNumber(other)));
  }
}
