// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_bend.dart';
import 'package:mapiah/src/neighboring_scraps/mp_scrap_sketch.dart';
import 'package:mapiah/src/neighboring_scraps/mp_space_vector.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';

/// A station of a scrap that the survey places.
typedef MPPlacedStation = ({MPSketchStation station, int number, Offset place});

/// Where a scrap goes on the map by its stations alone, before it is joined
/// to others, as Therion does: scaled, turned and moved to fit its stations,
/// and then bent so that each one is where the survey says.
class MPScrapPosition {
  final MPScrapSketch sketch;

  /// The stations the survey places, in the order of the file.
  final List<MPPlacedStation> stations;

  /// The group of stations its places are of: see
  /// `MPStationPositions.groupOf`. Null without stations.
  final int? group;

  /// From the drawing to the map without the bends: the nearest one that
  /// keeps the shapes.
  final MPPlaneSimilarity similarity;

  final MPScrapBend? _bend;

  MPScrapPosition._({
    required this.sketch,
    required this.stations,
    required this.group,
    required this.similarity,
    required MPScrapBend? bend,
  }) : _bend = bend;

  factory MPScrapPosition.of(MPScrapSketch sketch, MPStationNetwork network) {
    final List<(MPSketchStation, int)> known = <(MPSketchStation, int)>[
      for (final MPSketchStation station in sketch.stations)
        if (network.stationNumber(station.name) case final int number)
          if (network.positions.of(number) != null) (station, number),
    ];
    final int? group = known.isEmpty
        ? null
        : network.positions.groupOf(known.first.$2);
    final List<(MPSketchStation, int)> ofGroup = known
        .where(
          ((MPSketchStation, int) station) =>
              network.positions.groupOf(station.$2) == group,
        )
        .toList();
    final List<MPPlacedStation> stations =
        (sketch.projectionMode == THProjectionModeType.none)
        ? const <MPPlacedStation>[]
        : <MPPlacedStation>[
            for (final (MPSketchStation station, int number) in ofGroup)
              (
                station: station,
                number: number,
                place: _placeOf(station, number, sketch, ofGroup, network),
              ),
          ];

    if (stations.isEmpty) {
      return MPScrapPosition._(
        sketch: sketch,
        stations: const <MPPlacedStation>[],
        group: null,
        similarity: sketch.toMetres,
        bend: null,
      );
    }

    final MPPlaneSimilarity similarity = sketch.toMetres.then(
      MPPlaneSimilarity.fitting(<MPPointPair>[
        for (final MPPlacedStation station in stations)
          (
            from: sketch.toMetres.apply(station.station.position),
            to: station.place,
          ),
      ]),
    );

    return MPScrapPosition._(
      sketch: sketch,
      stations: stations,
      group: group,
      similarity: similarity,
      bend: _bendOf(stations, similarity, network),
    );
  }

  static MPScrapBend _bendOf(
    List<MPPlacedStation> stations,
    MPPlaneSimilarity similarity,
    MPStationNetwork network,
  ) {
    /// Of a station drawn twice, the last one is where the shots go.
    final Map<int, int> indexByNumber = <int, int>{
      for (final (int index, MPPlacedStation station) in stations.indexed)
        station.number: index,
    };

    return MPScrapBend(
      stations: <MPPointPair>[
        for (final MPPlacedStation station in stations)
          (from: similarity.apply(station.station.position), to: station.place),
      ],
      shots: <(int, int)>{
        for (final MapEntry<int, int> station in indexByNumber.entries)
          for (final MPStationArrow arrow in network.arrows[station.key])
            if (indexByNumber[arrow.end] case final int end)
              (math.min(station.value, end), math.max(station.value, end)),
      }.toList(),
    );
  }

  /// Where the station [number] goes on the map of the projection of
  /// [sketch], which has the stations [others].
  static Offset _placeOf(
    MPSketchStation station,
    int number,
    MPScrapSketch sketch,
    List<(MPSketchStation, int)> others,
    MPStationNetwork network,
  ) {
    final MPSpaceVector position = network.positions.of(number)!;

    return switch (sketch.projectionMode) {
      THProjectionModeType.elevation => Offset(
        (position.x * math.cos(sketch.elevationAngle)) -
            (position.y * math.sin(sketch.elevationAngle)),
        position.z,
      ),
      THProjectionModeType.extended => Offset(
        _extendedPlaceOf(station, number, others, network),
        position.z,
      ),
      _ => Offset(position.x, position.y),
    };
  }

  /// A station may be in more than one place of the extended elevation: the
  /// one of the shot to the station its `-from` says, or else to the nearest
  /// one in the scrap.
  static double _extendedPlaceOf(
    MPSketchStation station,
    int number,
    List<(MPSketchStation, int)> others,
    MPStationNetwork network,
  ) {
    final int? from = (station.from == null)
        ? null
        : network.stationNumber(station.from!);
    MPStationArrow? best;
    double bestSquare = double.infinity;

    for (final MPStationArrow arrow in network.arrows[number]) {
      if (arrow.end == from) {
        best = arrow;

        break;
      }

      for (final (MPSketchStation other, int otherNumber) in others) {
        final double square =
            (other.position - station.position).distanceSquared;

        if ((otherNumber == arrow.end) && (square < bestSquare)) {
          best = arrow;
          bestSquare = square;
        }
      }
    }

    return (best == null)
        ? network.extendedElevation.placeOf(number)
        : network.extendedElevation.placeAtStartOf(best);
  }

  /// Whether the survey says where it is.
  bool get isPlaced => stations.isNotEmpty;

  /// Where the point [point] of the drawing goes on the map, before the
  /// joins.
  Offset apply(Offset point) {
    final Offset place = similarity.apply(point);

    return _bend?.apply(place) ?? place;
  }
}
