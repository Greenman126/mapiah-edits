// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/neighboring_scraps/mp_extended_elevation.dart';
import 'package:mapiah/src/neighboring_scraps/mp_space_vector.dart';
import 'package:mapiah/src/neighboring_scraps/mp_station_positions.dart';
import 'package:mapiah/src/neighboring_scraps/mp_survey_measures.dart';

/// A shot seen from one of its stations. Each shot has two, one from each
/// end, as in Therion's `thdb1d_tree_arrow`.
class MPStationArrow {
  /// The place of its shot in [MPStationNetwork.shots].
  final int shotIndex;

  final int start;

  final int end;

  /// Whether it goes against its shot.
  final bool isReversed;

  const MPStationArrow({
    required this.shotIndex,
    required this.start,
    required this.end,
    required this.isReversed,
  });

  /// The one of the same shot from its other end.
  MPStationArrow get opposite => MPStationArrow(
    shotIndex: shotIndex,
    start: end,
    end: start,
    isReversed: !isReversed,
  );
}

/// The stations of a project and the shots between them, with where each
/// station is. The stations that are the same place, by the `equate` lines,
/// are one here, with one number.
class MPStationNetwork {
  final MPSurveyMeasures measures;

  final Map<String, int> _numbersByName = <String, int>{};

  /// The station each one is the same as, or itself: a union-find.
  final List<int> _parents = <int>[];

  /// The numbers of the stations with a `fix`.
  late final Set<int> fixedNumbers = <int>{
    for (final MPSurveyFix fix in measures.fixes) _find(_numberOf(fix.station)),
  };

  /// The shots with their numbers, except the ones from a station to itself.
  late final List<({int from, int to, MPSurveyShot shot})> shots =
      <({int from, int to, MPSurveyShot shot})>[
        for (final MPSurveyShot shot in measures.shots)
          if (_find(_numberOf(shot.from)) != _find(_numberOf(shot.to)))
            (
              from: _find(_numberOf(shot.from)),
              to: _find(_numberOf(shot.to)),
              shot: shot,
            ),
      ];

  /// The arrows that leave each station, the last shot first, as in Therion.
  late final List<List<MPStationArrow>> arrows = _newArrows();

  late final MPStationPositions positions = MPStationPositions.solve(this);

  late final MPExtendedElevation extendedElevation = MPExtendedElevation.unfold(
    this,
  );

  MPStationNetwork(this.measures) {
    for (final MPSurveyShot shot in measures.shots) {
      _numberOf(shot.from);
      _numberOf(shot.to);
    }

    for (final MPSurveyFix fix in measures.fixes) {
      _numberOf(fix.station);
    }

    measures.equates.forEach(_equate);
  }

  /// Gives the stations of an `equate` line a single number, the one of a
  /// station with coordinates if there is one, or else of the first one.
  void _equate(List<String> stations) {
    for (final String station in stations.skip(1)) {
      final int first = _find(_numberOf(stations.first));
      final int other = _find(_numberOf(station));

      if (fixedNumbers.contains(other) && !fixedNumbers.contains(first)) {
        _parents[first] = other;
      } else {
        _parents[other] = first;
      }
    }
  }

  /// How many numbers there are. The ones of the stations equated to another
  /// one are not used.
  int get stationCount => _parents.length;

  /// The number of the station with the full name [name], or null when no
  /// centreline has it.
  int? stationNumber(String name) {
    final int? number = _numbersByName[name];

    return (number == null) ? null : _find(number);
  }

  int _numberOf(String name) => _numbersByName.putIfAbsent(name, () {
    _parents.add(_parents.length);

    return _parents.length - 1;
  });

  int _find(int number) {
    int current = number;

    while (_parents[current] != current) {
      _parents[current] = _parents[_parents[current]];
      current = _parents[current];
    }

    return current;
  }

  List<List<MPStationArrow>> _newArrows() {
    final List<List<MPStationArrow>> arrows =
        List<List<MPStationArrow>>.generate(
          stationCount,
          (int _) => <MPStationArrow>[],
        );

    for (int index = shots.length - 1; index >= 0; index--) {
      final ({int from, int to, MPSurveyShot shot}) shot = shots[index];

      /// In this order, as in Therion both are put at the start of their
      /// station's list, and a station has only one of them.
      arrows[shot.from].add(
        MPStationArrow(
          shotIndex: index,
          start: shot.from,
          end: shot.to,
          isReversed: false,
        ),
      );
      arrows[shot.to].add(
        MPStationArrow(
          shotIndex: index,
          start: shot.to,
          end: shot.from,
          isReversed: true,
        ),
      );
    }

    return arrows;
  }

  /// Whether a shot goes from one of the stations to the other.
  bool hasShotBetween(int station, int other) =>
      arrows[station].any((MPStationArrow arrow) => arrow.end == other);

  /// The stations of the coordinates that count, by number: the first `fix`
  /// of each one, when all of them are in the same coordinate system and it
  /// is in metres. Mapiah doesn't convert between systems.
  late final Map<int, MPSpaceVector> fixedStations = _newFixedStations();

  Map<int, MPSpaceVector> _newFixedStations() {
    final Set<String?> systems = <String?>{
      for (final MPSurveyFix fix in measures.fixes) fix.cs?.toLowerCase(),
    };
    final Map<int, MPSpaceVector> fixed = <int, MPSpaceVector>{};

    if ((systems.length != 1) || _isAngular(systems.single)) {
      return fixed;
    }

    for (final MPSurveyFix fix in measures.fixes) {
      fixed.putIfAbsent(
        stationNumber(fix.station)!,
        () => MPSpaceVector(fix.x, fix.y, fix.z),
      );
    }

    return fixed;
  }

  static bool _isAngular(String? system) => const <String>{
    'lat-long',
    'long-lat',
    'epsg:4326',
    'epsg:4258',
  }.contains(system);
}
