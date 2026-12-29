// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:mapiah/src/neighboring_scraps/mp_space_vector.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_network.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';

/// Some shots in a row, as if they were a single one.
class _Traverse {
  final int from;

  final int to;

  /// The arrows of its shots, in order.
  final List<MPStationArrow> arrows;

  final MPSpaceVector vector;

  final MPSymmetricMatrix covariance;

  final MPSymmetricMatrix weight;

  _Traverse({
    required this.arrows,
    required this.vector,
    required this.covariance,
  }) : from = arrows.first.start,
       to = arrows.last.end,
       weight = covariance.inverse;
}

/// Where the stations are, with the errors of the loops spread over their
/// shots by least squares, as Survex does for Therion.
class MPStationPositions {
  /// The group of the stations placed by fixed ones.
  static const int fixedGroup = 0;

  static const int _maxIterations = 20000;

  /// The iterations stop when the error is this part of the first one.
  static const double _precision = 1e-20;

  /// How far a station can be from its mark: of Survex.
  static const double _positionVariance = 0.05 * 0.05 / 3;

  /// Of a shot that wasn't measured, so that any other one counts more.
  static const double _unsurveyedVariance = 1e6;

  final List<MPSpaceVector?> _positions;

  final List<int> _groups;

  MPStationPositions._(this._positions, this._groups);

  factory MPStationPositions.solve(MPStationNetwork network) {
    final MPStationPositions positions = MPStationPositions._(
      List<MPSpaceVector?>.filled(network.stationCount, null),
      List<int>.filled(network.stationCount, fixedGroup),
    );

    positions._solve(network);

    return positions;
  }

  /// Null for a station that no shot reaches.
  MPSpaceVector? of(int station) => _positions[station];

  /// The stations of different groups have no known place from each other.
  int groupOf(int station) => _groups[station];

  void _solve(MPStationNetwork network) {
    final Set<int> visited = <int>{};
    int group = fixedGroup;

    void solveFrom(int start, int group) {
      if (visited.contains(start) || network.arrows[start].isEmpty) {
        return;
      }

      final List<int> component = _componentOf(network, start);

      visited.addAll(component);
      _solveComponent(network, component, group);
    }

    network.fixedStations.forEach((int station, MPSpaceVector position) {
      _positions[station] = position;
    });

    for (final int station in network.fixedStations.keys) {
      solveFrom(station, fixedGroup);
    }

    for (int station = 0; station < network.stationCount; station++) {
      if (!visited.contains(station) && network.arrows[station].isNotEmpty) {
        group++;
        _positions[station] = MPSpaceVector.zero;
        solveFrom(station, group);
      }
    }
  }

  static List<int> _componentOf(MPStationNetwork network, int start) {
    final List<int> component = <int>[start];
    final Set<int> visited = <int>{start};

    for (int index = 0; index < component.length; index++) {
      for (final MPStationArrow arrow in network.arrows[component[index]]) {
        if (visited.add(arrow.end)) {
          component.add(arrow.end);
        }
      }
    }

    return component;
  }

  /// Places the stations of [component], some of which already are, being
  /// fixed.
  void _solveComponent(
    MPStationNetwork network,
    List<int> component,
    int group,
  ) {
    final Set<int> anchors = component
        .where((int station) => _positions[station] != null)
        .toSet();
    final Map<int, int> degrees = <int, int>{
      for (final int station in component)
        station: network.arrows[station].length,
    };

    for (final int station in component) {
      _groups[station] = group;
    }

    /// The stations at the ends of passages with no loop don't change the
    /// others, so they are placed at the end, from the last one removed.
    final List<int> ends = <int>[
      for (final int station in component)
        if ((degrees[station] == 1) && !anchors.contains(station)) station,
    ];
    final Set<int> removed = <int>{};
    final List<MPStationArrow> branches = <MPStationArrow>[];

    for (int index = 0; index < ends.length; index++) {
      final int station = ends[index];
      final MPStationArrow? arrow = network.arrows[station]
          .where((MPStationArrow arrow) => !removed.contains(arrow.end))
          .firstOrNull;

      removed.add(station);

      if (arrow == null) {
        continue;
      }

      branches.add(arrow);
      degrees[arrow.end] = degrees[arrow.end]! - 1;

      if ((degrees[arrow.end] == 1) && !anchors.contains(arrow.end)) {
        ends.add(arrow.end);
      }
    }

    _placeLoops(
      _traverses(
        network: network,
        stations: component
            .where((int station) => !removed.contains(station))
            .toList(),
        removed: removed,
        isJunction: (int station) =>
            anchors.contains(station) || (degrees[station] != 2),
      ),
      network,
    );

    for (final MPStationArrow branch in branches.reversed) {
      _positions[branch.start] =
          _positions[branch.end]! - _vectorOf(network, branch);
    }
  }

  static MPSpaceVector _vectorOf(
    MPStationNetwork network,
    MPStationArrow arrow,
  ) {
    final MPSurveyShot shot = network.shots[arrow.shotIndex].shot;
    final MPSpaceVector vector = MPSpaceVector(shot.dx, shot.dy, shot.dz);

    return arrow.isReversed ? -vector : vector;
  }

  /// How unsure the vector of [shot] is, from its readings.
  static MPSymmetricMatrix _covarianceOf(MPSurveyShot shot) {
    if (shot.isUnsurveyed) {
      return const MPSymmetricMatrix.uniform(_unsurveyedVariance);
    }

    final double horizontal = math.sqrt(
      (shot.dx * shot.dx) + (shot.dy * shot.dy),
    );
    final double length = math.sqrt(
      (horizontal * horizontal) + (shot.dz * shot.dz),
    );
    const MPSymmetricMatrix position = MPSymmetricMatrix.uniform(
      _positionVariance,
    );

    if (length == 0) {
      return position;
    }

    final MPSpaceVector along =
        MPSpaceVector(shot.dx, shot.dy, shot.dz) *
        (shot.precision.length / length);

    if (horizontal == 0) {
      final double plumb = shot.dz * shot.precision.gradient;

      return position +
          MPSymmetricMatrix.along(along) +
          MPSymmetricMatrix(plumb * plumb, plumb * plumb, 0, 0, 0, 0);
    }

    final MPSpaceVector turned =
        MPSpaceVector(shot.dy, -shot.dx, 0) * shot.precision.bearing;
    final MPSpaceVector tilted =
        MPSpaceVector(
          -shot.dz * shot.dx / horizontal,
          -shot.dz * shot.dy / horizontal,
          horizontal,
        ) *
        shot.precision.gradient;

    return position +
        MPSymmetricMatrix.along(along) +
        MPSymmetricMatrix.along(turned) +
        MPSymmetricMatrix.along(tilted);
  }

  /// The shots between the junctions of [stations], in rows.
  static List<_Traverse> _traverses({
    required MPStationNetwork network,
    required List<int> stations,
    required Set<int> removed,
    required bool Function(int station) isJunction,
  }) {
    final Set<int> usedShots = <int>{};
    final List<_Traverse> traverses = <_Traverse>[];

    for (final int station in stations.where(isJunction)) {
      for (final MPStationArrow first in network.arrows[station]) {
        if (removed.contains(first.end) || !usedShots.add(first.shotIndex)) {
          continue;
        }

        final List<MPStationArrow> arrows = <MPStationArrow>[first];

        while (!isJunction(arrows.last.end)) {
          final MPStationArrow next = network.arrows[arrows.last.end]
              .firstWhere(
                (MPStationArrow arrow) =>
                    !removed.contains(arrow.end) &&
                    !usedShots.contains(arrow.shotIndex),
              );

          usedShots.add(next.shotIndex);
          arrows.add(next);
        }

        traverses.add(
          _Traverse(
            arrows: arrows,
            vector: arrows.fold(
              MPSpaceVector.zero,
              (MPSpaceVector sum, MPStationArrow arrow) =>
                  sum + _vectorOf(network, arrow),
            ),
            covariance: arrows.fold(
              MPSymmetricMatrix.zero,
              (MPSymmetricMatrix sum, MPStationArrow arrow) =>
                  sum + _covarianceOf(network.shots[arrow.shotIndex].shot),
            ),
          ),
        );
      }
    }

    return traverses;
  }

  /// Places the stations of [traverses]: first the junctions, all together,
  /// and then the ones between them.
  void _placeLoops(List<_Traverse> traverses, MPStationNetwork network) {
    final List<int> free = _placeJunctionsRoughly(traverses);

    _adjustJunctions(traverses, free);

    for (final _Traverse traverse in traverses) {
      final MPSpaceVector start = _positions[traverse.from]!;
      final MPSpaceVector error =
          traverse.weight *
          (_positions[traverse.to]! - start - traverse.vector);
      MPSpaceVector vector = MPSpaceVector.zero;
      MPSymmetricMatrix covariance = MPSymmetricMatrix.zero;

      for (final MPStationArrow arrow in traverse.arrows.take(
        traverse.arrows.length - 1,
      )) {
        vector = vector + _vectorOf(network, arrow);
        covariance =
            covariance + _covarianceOf(network.shots[arrow.shotIndex].shot);
        _positions[arrow.end] = start + vector + (covariance * error);
      }
    }
  }

  /// Places the junctions following any way to them, and gives the ones that
  /// aren't fixed.
  List<int> _placeJunctionsRoughly(List<_Traverse> traverses) {
    final Map<int, List<_Traverse>> traversesByStation =
        <int, List<_Traverse>>{};

    for (final _Traverse traverse in traverses) {
      for (final int station in <int>{traverse.from, traverse.to}) {
        traversesByStation
            .putIfAbsent(station, () => <_Traverse>[])
            .add(traverse);
      }
    }

    final List<int> placed = traversesByStation.keys
        .where((int station) => _positions[station] != null)
        .toList();
    final int fixedCount = placed.length;

    for (int index = 0; index < placed.length; index++) {
      final int station = placed[index];

      for (final _Traverse traverse in traversesByStation[station]!) {
        final bool isForward = (traverse.from == station);
        final int other = isForward ? traverse.to : traverse.from;

        if (_positions[other] == null) {
          _positions[other] =
              _positions[station]! +
              (isForward ? traverse.vector : -traverse.vector);
          placed.add(other);
        }
      }
    }

    return placed.sublist(fixedCount);
  }

  /// Moves the junctions in [free] to where the errors of [traverses] are the
  /// least, by the conjugate gradient method.
  void _adjustJunctions(List<_Traverse> traverses, List<int> free) {
    final Map<int, int> indexes = <int, int>{
      for (final (int index, int station) in free.indexed) station: index,
    };
    final List<MPSpaceVector> residuals = List<MPSpaceVector>.filled(
      free.length,
      MPSpaceVector.zero,
    );
    final List<MPSymmetricMatrix> diagonal = List<MPSymmetricMatrix>.filled(
      free.length,
      MPSymmetricMatrix.zero,
    );
    final List<(int?, int?, MPSymmetricMatrix)> links =
        <(int?, int?, MPSymmetricMatrix)>[];

    for (final _Traverse traverse in traverses) {
      final int? from = indexes[traverse.from];
      final int? to = indexes[traverse.to];

      if (from == to) {
        continue;
      }

      final MPSpaceVector error =
          traverse.weight *
          (_positions[traverse.from]! +
              traverse.vector -
              _positions[traverse.to]!);

      links.add((from, to, traverse.weight));

      if (from != null) {
        residuals[from] = residuals[from] - error;
        diagonal[from] = diagonal[from] + traverse.weight;
      }
      if (to != null) {
        residuals[to] = residuals[to] + error;
        diagonal[to] = diagonal[to] + traverse.weight;
      }
    }

    final List<MPSpaceVector> moves = _conjugateGradient(
      links: links,
      residuals: residuals,
      preconditioner: <MPSymmetricMatrix>[
        for (final MPSymmetricMatrix block in diagonal) block.inverse,
      ],
    );

    for (final (int index, int station) in free.indexed) {
      _positions[station] = _positions[station]! + moves[index];
    }
  }

  static double _dot(List<MPSpaceVector> a, List<MPSpaceVector> b) {
    double sum = 0;

    for (int index = 0; index < a.length; index++) {
      sum += a[index].dot(b[index]);
    }

    return sum;
  }

  static List<MPSpaceVector> _conjugateGradient({
    required List<(int?, int?, MPSymmetricMatrix)> links,
    required List<MPSpaceVector> residuals,
    required List<MPSymmetricMatrix> preconditioner,
  }) {
    final int count = residuals.length;
    final List<MPSpaceVector> moves = List<MPSpaceVector>.filled(
      count,
      MPSpaceVector.zero,
    );
    List<MPSpaceVector> conditioned = <MPSpaceVector>[
      for (int i = 0; i < count; i++) preconditioner[i] * residuals[i],
    ];
    List<MPSpaceVector> direction = conditioned;
    double error = _dot(residuals, conditioned);
    final double goal = error * _precision;

    for (
      int iteration = 0;
      (iteration < _maxIterations) && (error > goal);
      iteration++
    ) {
      final List<MPSpaceVector> product = _product(links, direction);
      final double step = error / _dot(direction, product);

      for (int i = 0; i < count; i++) {
        moves[i] = moves[i] + (direction[i] * step);
        residuals[i] = residuals[i] - (product[i] * step);
      }

      conditioned = <MPSpaceVector>[
        for (int i = 0; i < count; i++) preconditioner[i] * residuals[i],
      ];

      final double newError = _dot(residuals, conditioned);
      final double keptPart = newError / error;

      direction = <MPSpaceVector>[
        for (int i = 0; i < count; i++)
          conditioned[i] + (direction[i] * keptPart),
      ];
      error = newError;
    }

    return moves;
  }

  static List<MPSpaceVector> _product(
    List<(int?, int?, MPSymmetricMatrix)> links,
    List<MPSpaceVector> vector,
  ) {
    final List<MPSpaceVector> product = List<MPSpaceVector>.filled(
      vector.length,
      MPSpaceVector.zero,
    );

    for (final (int? from, int? to, MPSymmetricMatrix weight) in links) {
      final MPSpaceVector difference =
          weight *
          (((from == null) ? MPSpaceVector.zero : vector[from]) -
              ((to == null) ? MPSpaceVector.zero : vector[to]));

      if (from != null) {
        product[from] = product[from] + difference;
      }
      if (to != null) {
        product[to] = product[to] - difference;
      }
    }

    return product;
  }
}
