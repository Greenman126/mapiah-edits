// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/th_join_index_aux.dart';
import 'package:mapiah/src/auxiliary/th_station_index_aux.dart';
import 'package:mapiah/src/auxiliary/th_station_references_aux.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/th_angle_unit_part.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:mapiah/src/neighboring_scraps/mp_plane_similarity.dart';

/// What tells a scrap from the others of the project: the canonical path of
/// its file and its MPID there.
typedef MPScrapKey = ({String filePath, int mpID});

/// A point of a scrap that can be joined: a point of a line, by its place in
/// [MPSketchLine.points], or a point element.
typedef MPJoinPoint = ({MPScrapKey scrap, int mpID, int index});

/// A `point station` with a name.
class MPSketchStation {
  final int mpID;

  final Offset position;

  /// The full name of its station.
  final String name;

  /// The station before it, that its `-from` says; null without it.
  final String? from;

  const MPSketchStation({
    required this.mpID,
    required this.position,
    required this.name,
    required this.from,
  });
}

/// A line of a scrap, with its points in the order Therion follows: the
/// other way round with `-reverse on`, or in a flipped scrap.
class MPSketchLine {
  static const Set<THLineType> _typesNotTurnedByFlip = <THLineType>{
    THLineType.arrow,
    THLineType.gradient,
    THLineType.waterFlow,
  };

  final int mpID;

  final THLineType type;

  final List<Offset> points;

  /// Whether [points] are the other way round than in the file.
  final bool isTurned;

  final bool isClosed;

  final THOptionChoicesOutlineType outline;

  /// Whether each part between two points is a wall one can see: the scrap is
  /// open where it isn't.
  final List<bool> isWallPart;

  /// The place in [points] of each `-mark`.
  final Map<String, int> marks;

  /// What `-adjust` each of [points] has, if any.
  final List<THOptionChoicesAdjustType?> adjusts;

  MPSketchLine._({
    required this.mpID,
    required this.type,
    required this.points,
    required this.isTurned,
    required this.isClosed,
    required this.outline,
    required this.isWallPart,
    required this.marks,
    required this.adjusts,
  });

  factory MPSketchLine.of(
    THLine line,
    List<THLineSegment> segments, {
    required bool isScrapFlipped,
  }) {
    final List<Offset> points = <Offset>[
      for (final THLineSegment segment in segments)
        segment.endPoint.coordinates,
    ];
    final THCommandOption? close = line.getOption(THCommandOptionType.close);
    final bool isClosed = (close is THCloseCommandOption)
        ? (close.choice == THOptionChoicesOnOffAutoType.on) ||
              ((close.choice == THOptionChoicesOnOffAutoType.auto) &&
                  (points.first == points.last))
        : (points.first == points.last);
    final bool isTurned =
        MPCommandOptionAux.isReversed(line) !=
        (isScrapFlipped && !_typesNotTurnedByFlip.contains(line.lineType));
    final THCommandOption? outline = line.getOption(
      THCommandOptionType.outline,
    );
    final List<bool> isWallPart = _wallPartsOf(line, segments);
    final List<THOptionChoicesAdjustType?> adjusts =
        <THOptionChoicesAdjustType?>[
          for (final THLineSegment segment in segments)
            switch (segment.getOption(THCommandOptionType.adjust)) {
              final THAdjustCommandOption adjust => adjust.choice,
              _ => null,
            },
        ];

    if (isClosed) {
      points.last = points.first;
    }

    int placeOf(int index) => isTurned ? (points.length - 1 - index) : index;

    return MPSketchLine._(
      mpID: line.mpID,
      type: line.lineType,
      points: isTurned ? points.reversed.toList() : points,
      isTurned: isTurned,
      isClosed: isClosed,
      outline: (outline is THOutlineCommandOption)
          ? outline.choice
          : ((line.lineType == THLineType.wall)
                ? THOptionChoicesOutlineType.out
                : THOptionChoicesOutlineType.none),
      isWallPart: isTurned ? isWallPart.reversed.toList() : isWallPart,
      marks: <String, int>{
        for (final (int index, THLineSegment segment) in segments.indexed)
          if (segment.getOption(THCommandOptionType.mark)
              case final THMarkCommandOption mark)
            mark.mark: placeOf(index),
      },

      /// Turning a line, Therion leaves these one place away from their
      /// points.
      adjusts: isTurned
          ? <THOptionChoicesAdjustType?>[
              adjusts.first,
              ...adjusts.skip(1).toList().reversed,
            ]
          : adjusts,
    );
  }

  static List<bool> _wallPartsOf(THLine line, List<THLineSegment> segments) {
    final bool isWall = (line.lineType == THLineType.wall);
    String? subtype = MPCommandOptionAux.getSubtype(line);
    final List<bool> isWallPart = <bool>[];

    for (final THLineSegment segment in segments.take(segments.length - 1)) {
      subtype = MPCommandOptionAux.getSubtype(segment) ?? subtype;
      isWallPart.add(isWall && (subtype != 'invisible'));
    }

    return isWallPart;
  }

  /// The place in [points] of the line point a `join` calls [mark]: `end`,
  /// its place in the file or a mark; null when there is none.
  int? indexOfMark(String mark) {
    final int? place = (mark == 'end')
        ? (points.length - 1)
        : int.tryParse(mark);

    return ((place != null) && (place < points.length))
        ? (isTurned ? (points.length - 1 - place) : place)
        : marks[mark];
  }
}

/// What a scrap has that matters to where it goes on the map.
class MPScrapSketch {
  static const Map<THLengthUnitType, double> _metresPerUnit =
      <THLengthUnitType, double>{
        THLengthUnitType.centimeter: 0.01,
        THLengthUnitType.feet: 0.3048,
        THLengthUnitType.inch: 0.0254,
        THLengthUnitType.meter: 1,
        THLengthUnitType.yard: 0.9144,
      };

  static const Map<THAngleUnitType, double> _degreesPerUnit =
      <THAngleUnitType, double>{
        THAngleUnitType.degree: 1,
        THAngleUnitType.grad: 0.9,
        THAngleUnitType.mil: 0.9,
        THAngleUnitType.minute: 1 / 60,
      };

  static const double _radiansPerDegree = math.pi / 180;

  final MPScrapKey key;

  final TH2File th2File;

  final THScrap scrap;

  /// What tells its projection from others: see
  /// [THJoinIndexAux.projectionOf].
  final String projection;

  final THProjectionModeType projectionMode;

  /// Of an elevation, in radians.
  final double elevationAngle;

  /// From the drawing to metres, as `-scale` and `-flip` say.
  final MPPlaneSimilarity toMetres;

  final List<MPSketchStation> stations;

  /// By MPID, in the order of the file.
  final Map<int, MPSketchLine> lines;

  MPScrapSketch._({
    required this.key,
    required this.th2File,
    required this.scrap,
    required this.projection,
    required this.projectionMode,
    required this.elevationAngle,
    required this.toMetres,
    required this.stations,
    required this.lines,
  });

  /// The one of [scrap] of [th2File], the file at the canonical [filePath].
  /// Its names are read in the surveys [namespace], nearest first.
  factory MPScrapSketch.of({
    required THScrap scrap,
    required TH2File th2File,
    required String filePath,
    required List<String> namespace,
  }) {
    final THCommandOption? projection = scrap.getOption(
      THCommandOptionType.projection,
    );
    final THOptionChoicesFlipType flip = _flipOf(scrap);
    final List<MPSketchStation> stations = <MPSketchStation>[];
    final Map<int, MPSketchLine> lines = <int, MPSketchLine>{};

    for (final THElement element in scrap.getChildren(th2File)) {
      if (element is THPoint) {
        final MPSketchStation? station = _stationOf(
          element,
          th2File,
          namespace,
        );

        if (station != null) {
          stations.add(station);
        }
      } else if (element is THLine) {
        final List<THLineSegment> segments = element.getLineSegments(th2File);

        if (segments.isNotEmpty) {
          lines[element.mpID] = MPSketchLine.of(
            element,
            segments,
            isScrapFlipped: flip != THOptionChoicesFlipType.none,
          );
        }
      }
    }

    return MPScrapSketch._(
      key: (filePath: filePath, mpID: scrap.mpID),
      th2File: th2File,
      scrap: scrap,
      projection: THJoinIndexAux.projectionOf(scrap),
      projectionMode: MPCommandOptionAux.getScrapProjectionMode(scrap),
      elevationAngle: (projection is THProjectionCommandOption)
          ? ((projection.elevationAngle?.value ?? 0) *
                (_degreesPerUnit[projection.elevationUnit?.unit] ?? 1) *
                _radiansPerDegree)
          : 0,
      toMetres: _scaleOf(scrap).then(_flipSimilarity(flip)),
      stations: stations,
      lines: lines,
    );
  }

  static MPSketchStation? _stationOf(
    THPoint point,
    TH2File th2File,
    List<String> namespace,
  ) {
    final String? name = (point.pointType == THPointType.station)
        ? THStationReferencesAux.fullNameOfPoint(
            point: point,
            th2File: th2File,
            namespace: namespace,
          )
        : null;
    final THCommandOption? from = point.getOption(THCommandOptionType.from);

    return (name == null)
        ? null
        : MPSketchStation(
            mpID: point.mpID,
            position: point.position.coordinates,
            name: name,
            from: (from is THFromCommandOption)
                ? THStationIndexAux.fullName(from.station, namespace)
                : null,
          );
  }

  static THOptionChoicesFlipType _flipOf(THScrap scrap) {
    final THCommandOption? flip = scrap.getOption(THCommandOptionType.flip);

    return (flip is THFlipCommandOption)
        ? flip.choice
        : THOptionChoicesFlipType.none;
  }

  static MPPlaneSimilarity _flipSimilarity(THOptionChoicesFlipType flip) =>
      switch (flip) {
        THOptionChoicesFlipType.none => MPPlaneSimilarity.identity,
        THOptionChoicesFlipType.vertical => const MPPlaneSimilarity(
          a: 1,
          b: 0,
          isMirrored: true,
        ),

        /// Mirrored the other way, which is the same after half a turn.
        THOptionChoicesFlipType.horizontal => const MPPlaneSimilarity(
          a: -1,
          b: 0,
          isMirrored: true,
        ),
      };

  static MPPlaneSimilarity _scaleOf(THScrap scrap) {
    final THCommandOption? scale = scrap.getOption(
      THCommandOptionType.scrapScale,
    );

    if (scale is! THScrapScaleCommandOption) {
      return MPPlaneSimilarity.identity;
    }

    final double unit = _metresPerUnit[scale.unitPart.unit]!;
    final List<double> numbers = <double>[
      for (final part in scale.numericSpecifications) part.value,
    ];

    return (numbers.length == 8)
        ? MPPlaneSimilarity.fromTwoPoints(
            from1: Offset(numbers[0], numbers[1]),
            from2: Offset(numbers[2], numbers[3]),
            to1: Offset(numbers[4], numbers[5]) * unit,
            to2: Offset(numbers[6], numbers[7]) * unit,
          )
        : MPPlaneSimilarity(a: scale.lengthUnitsPerPoint * unit, b: 0);
  }

  /// Where the point element [mpID] is drawn, or null when it isn't one of
  /// the scrap's.
  Offset? pointPlaceOf(int mpID) {
    final THElement? element = th2File.tryElementByMPID(mpID);

    return ((element is THPoint) && (element.parentMPID == key.mpID))
        ? element.position.coordinates
        : null;
  }
}
