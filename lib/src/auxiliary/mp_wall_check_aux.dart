// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math';
import 'dart:ui';

import 'package:mapiah/src/auxiliary/mp_scrap_outline_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/types/th_length_unit_type.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';

enum MPWallProblemKind {
  /// A wall crosses itself or another wall.
  crossing,

  /// Two ends of walls almost meet: the gap is too small to be a passage.
  gap,

  /// The straight line with which Therion closes an opening goes through a
  /// wall, so the outline isn't the one drawn.
  closingLineCrossing,
}

/// Something wrong with the walls of a scrap, and where it is.
typedef MPWallProblem = ({MPWallProblemKind kind, Offset position});

/// A place where the walls are open, and Therion closes them with a straight
/// line. It is usual where the passage goes on in another scrap.
typedef MPWallOpening = ({Offset from, Offset to});

/// What [MPWallCheckAux.check] finds.
class MPWallCheck {
  /// Crossings first, in the order in which they are found.
  final List<MPWallProblem> problems;

  final List<MPWallOpening> openings;

  const MPWallCheck({required this.problems, required this.openings});

  static const MPWallCheck empty = MPWallCheck(
    problems: <MPWallProblem>[],
    openings: <MPWallOpening>[],
  );

  bool get isEmpty => problems.isEmpty && openings.isEmpty;
}

/// A short straight piece of a closed contour.
class _Piece {
  final Offset from;
  final Offset to;

  /// Whether it is of a line, and not of the closing of an opening.
  final bool isWall;

  /// The piece after it in the contour.
  late final _Piece next;

  final Rect bounds;

  _Piece({required this.from, required this.to, required this.isWall})
    : bounds = Rect.fromPoints(from, to);
}

/// Some pieces that follow each other, usually.
class _Run {
  final List<_Piece> pieces;
  final Rect bounds;

  _Run(this.pieces)
    : bounds = pieces
          .map((_Piece piece) => piece.bounds)
          .reduce((Rect a, Rect b) => a.expandToInclude(b));
}

/// Checks the walls of a scrap, and the other lines of its outline, for the
/// mistakes that spoil the outline Therion makes with them.
///
/// Therion itself says little about them: it closes every opening with a
/// straight line without a word, and warns of an outline that crosses itself
/// only when its loops cancel each other (`draw_upscrap`).
class MPWallCheckAux {
  /// With [isLineInProgress], a line is being drawn: the walls are open because
  /// they aren't finished, so only their crossings are looked for.
  static MPWallCheck check(
    THScrap scrap, {
    required TH2File th2File,
    bool isLineInProgress = false,
  }) {
    final List<MPOutlineContour> contours = MPScrapOutlineAux.contoursOf(
      scrap,
      th2File: th2File,
    );

    if (contours.isEmpty) {
      return MPWallCheck.empty;
    }

    final double maximumGap = _maximumGap(scrap, contours: contours);
    final double minimumGap = maximumGap * mpWallCheckHarmlessGapFactor;
    final double flatness = maximumGap * mpWallCheckFlatnessFactor;
    final double samePlace = maximumGap * mpWallCheckSamePlaceFactor;
    final List<_Piece> pieces = <_Piece>[];
    final List<Offset> freeEnds = <Offset>[];
    final List<MPWallProblem> gaps = <MPWallProblem>[];
    final List<MPWallOpening> openings = <MPWallOpening>[];

    for (final MPOutlineContour contour in contours) {
      /// The closing line of a single wall goes through it whenever the wall
      /// meanders: it only means that the other side isn't drawn yet.
      final bool isClosingChecked =
          !isLineInProgress && (_lineCount(contour) > 1);

      pieces.addAll(
        _piecesOf(
          contour,
          flatness: flatness,
          samePlace: samePlace,
          isClosingChecked: isClosingChecked,
        ),
      );

      for (final MPOutlineCurve curve in contour.curves) {
        if (curve.lineMPID != null) {
          continue;
        }

        final double length = (curve.to - curve.from).distance;

        freeEnds
          ..add(curve.from)
          ..add(curve.to);

        if (isLineInProgress || (length <= minimumGap)) {
          continue;
        }

        if (length <= maximumGap) {
          gaps.add((
            kind: MPWallProblemKind.gap,
            position: Offset.lerp(curve.from, curve.to, 0.5)!,
          ));
        } else {
          openings.add((from: curve.from, to: curve.to));
        }
      }
    }

    final List<MPWallProblem> crossings = _crossings(
      pieces,
      samePlace: samePlace,
      isIgnoredAt: (Offset position) => freeEnds.any(
        /// A wall that ends at another one may go through it by a hair.
        (Offset end) => (end - position).distance <= minimumGap,
      ),
      mergeDistance: minimumGap,
    );

    return MPWallCheck(
      problems: <MPWallProblem>[...crossings, ...gaps],
      openings: openings,
    );
  }

  static int _lineCount(MPOutlineContour contour) => contour.curves
      .map((MPOutlineCurve curve) => curve.lineMPID)
      .nonNulls
      .toSet()
      .length;

  /// The longest gap that is taken for a mistake, in drawing units: too narrow
  /// for a caver or, without a usable scale, a small part of the scrap.
  static double _maximumGap(
    THScrap scrap, {
    required List<MPOutlineContour> contours,
  }) {
    final THCommandOption? scale = scrap.getOption(
      THCommandOptionType.scrapScale,
    );

    if (scale is THScrapScaleCommandOption) {
      final double metersPerUnit =
          scale.lengthUnitsPerPoint.abs() *
          switch (scale.unitPart.unit) {
            THLengthUnitType.centimeter => mpMetersPerCentimeter,
            THLengthUnitType.feet => mpMetersPerFoot,
            THLengthUnitType.inch => mpMetersPerInch,
            THLengthUnitType.meter => 1.0,
            THLengthUnitType.yard => mpMetersPerYard,
          };

      if (metersPerUnit.isFinite && (metersPerUnit > 0)) {
        return mpWallCheckMaximumGapMeters / metersPerUnit;
      }
    }

    double left = double.infinity;
    double top = double.infinity;
    double right = double.negativeInfinity;
    double bottom = double.negativeInfinity;

    for (final MPOutlineContour contour in contours) {
      for (final MPOutlineCurve curve in contour.curves) {
        left = min(left, curve.to.dx);
        top = min(top, curve.to.dy);
        right = max(right, curve.to.dx);
        bottom = max(bottom, curve.to.dy);
      }
    }

    return Offset(right - left, bottom - top).distance *
        mpWallCheckMaximumGapFactorWithoutScale;
  }

  /// [contour] as straight pieces, none of them shorter than [samePlace] nor
  /// farther than [flatness] from its curves.
  static List<_Piece> _piecesOf(
    MPOutlineContour contour, {
    required double flatness,
    required double samePlace,
    required bool isClosingChecked,
  }) {
    final List<_Piece> pieces = <_Piece>[];
    Offset from = contour.curves.first.from;

    void addPiece(Offset to, {required bool isWall}) {
      if ((to - from).distance > samePlace) {
        pieces.add(_Piece(from: from, to: to, isWall: isWall));
        from = to;
      }
    }

    for (final MPOutlineCurve curve in contour.curves) {
      final Offset? c1 = curve.c1;
      final Offset? c2 = curve.c2;
      final bool isWall = curve.lineMPID != null;

      if ((c1 != null) && (c2 != null)) {
        final int count = _pieceCount(
          curve.from,
          c1,
          c2,
          curve.to,
          tolerance: flatness,
        );

        for (int i = 1; i < count; i++) {
          addPiece(
            _bezierPoint(curve.from, c1, c2, curve.to, i / count),
            isWall: isWall,
          );
        }
      }
      addPiece(curve.to, isWall: isWall);
    }

    for (int i = 0; i < pieces.length; i++) {
      pieces[i].next = pieces[(i + 1) % pieces.length];
    }

    return isClosingChecked
        ? pieces
        : pieces.where((_Piece piece) => piece.isWall).toList();
  }

  /// In how many pieces a curve is within [tolerance] of them.
  static int _pieceCount(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3, {
    required double tolerance,
  }) {
    final double bend = max(
      (p0 - (p1 * 2) + p2).distance,
      (p1 - (p2 * 2) + p3).distance,
    );

    /// A curve cut in n pieces is at most 6 · bend / (8 · n²) from them.
    return sqrt(bend * 0.75 / tolerance)
        .ceil()
        .clamp(1, mpWallCheckMaximumPiecesPerCurve);
  }

  static Offset _bezierPoint(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double t,
  ) {
    final double s = 1 - t;

    return (p0 * (s * s * s)) +
        (p1 * (3 * s * s * t)) +
        (p2 * (3 * s * t * t)) +
        (p3 * (t * t * t));
  }

  static List<MPWallProblem> _crossings(
    List<_Piece> pieces, {
    required double samePlace,
    required bool Function(Offset position) isIgnoredAt,
    required double mergeDistance,
  }) {
    final List<MPWallProblem> crossings = <MPWallProblem>[];

    void addCrossing(_Piece a, _Piece b) {
      if (!_touches(a.bounds, b.bounds, samePlace) ||
          (!a.isWall && !b.isWall)) {
        return;
      }

      final Offset? position = _crossing(a, b, samePlace: samePlace);

      if ((position == null) ||
          isIgnoredAt(position) ||
          crossings.any(
            (MPWallProblem crossing) =>
                (crossing.position - position).distance <= mergeDistance,
          )) {
        return;
      }

      crossings.add((
        kind: (a.isWall && b.isWall)
            ? MPWallProblemKind.crossing
            : MPWallProblemKind.closingLineCrossing,
        position: position,
      ));
    }

    /// Whole runs of pieces are compared first: there are far fewer of them.
    final List<_Run> runs = _runsOf(pieces)
      ..sort((_Run a, _Run b) => a.bounds.left.compareTo(b.bounds.left));
    final List<_Run> open = <_Run>[];

    for (final _Run run in runs) {
      open.removeWhere(
        (_Run other) => other.bounds.right < run.bounds.left - samePlace,
      );

      for (int i = 0; i < run.pieces.length; i++) {
        for (int j = i + 1; j < run.pieces.length; j++) {
          addCrossing(run.pieces[i], run.pieces[j]);
        }
      }

      for (final _Run other in open) {
        if (!_touches(run.bounds, other.bounds, samePlace)) {
          continue;
        }

        for (final _Piece piece in run.pieces) {
          if (!_touches(piece.bounds, other.bounds, samePlace)) {
            continue;
          }

          for (final _Piece otherPiece in other.pieces) {
            addCrossing(piece, otherPiece);
          }
        }
      }

      open.add(run);
    }

    return crossings;
  }

  static List<_Run> _runsOf(List<_Piece> pieces) => <_Run>[
    for (int start = 0; start < pieces.length; start += mpWallCheckRunLength)
      _Run(
        pieces.sublist(start, min(start + mpWallCheckRunLength, pieces.length)),
      ),
  ];

  /// `Rect.overlaps` is never true for the box of a horizontal or vertical line.
  static bool _touches(Rect a, Rect b, double margin) =>
      (a.left <= b.right + margin) &&
      (a.right >= b.left - margin) &&
      (a.top <= b.bottom + margin) &&
      (a.bottom >= b.top - margin);

  /// Where [a] and [b] go through each other, or null when they don't, also
  /// when they only touch or lie on top of each other.
  static Offset? _crossing(_Piece a, _Piece b, {required double samePlace}) {
    if (identical(a.next, b) || identical(b.next, a)) {
      return null;
    }

    if (_isSame(a.to, b.to, samePlace)) {
      return !_isWallEnd(a) &&
              !_isWallEnd(b) &&
              _areSidesSwapped(a.to, a.from, a.next.to, b.from, b.next.to)
          ? a.to
          : null;
    }

    /// The other pairs of ends at the same place are those of other pieces.
    if (_isSame(a.from, b.from, samePlace) ||
        _isSame(a.from, b.to, samePlace) ||
        _isSame(a.to, b.from, samePlace)) {
      return null;
    }

    if (_isOn(a.to, b, samePlace)) {
      return !_isWallEnd(a) &&
              _areSidesSwapped(a.to, a.from, a.next.to, b.from, b.to)
          ? a.to
          : null;
    }
    if (_isOn(b.to, a, samePlace)) {
      return !_isWallEnd(b) &&
              _areSidesSwapped(b.to, b.from, b.next.to, a.from, a.to)
          ? b.to
          : null;
    }

    /// The ends of the pieces before them.
    if (_isOn(a.from, b, samePlace) || _isOn(b.from, a, samePlace)) {
      return null;
    }

    final Offset directionA = a.to - a.from;
    final Offset directionB = b.to - b.from;
    final double determinant = _cross(directionA, directionB);

    if (determinant == 0) {
      return null;
    }

    final Offset start = b.from - a.from;
    final double alongA = _cross(start, directionB) / determinant;
    final double alongB = _cross(start, directionA) / determinant;

    return ((alongA > 0) && (alongA < 1) && (alongB > 0) && (alongB < 1))
        ? a.from + (directionA * alongA)
        : null;
  }

  /// Whether a wall ends, or starts, at the end of [piece]: there it can only
  /// touch another one.
  static bool _isWallEnd(_Piece piece) => piece.isWall != piece.next.isWall;

  static double _cross(Offset a, Offset b) => (a.dx * b.dy) - (a.dy * b.dx);

  static bool _isSame(Offset a, Offset b, double samePlace) =>
      (a - b).distance <= samePlace;

  static bool _isOn(Offset point, _Piece piece, double samePlace) {
    final Offset direction = piece.to - piece.from;
    final double along =
        (((point.dx - piece.from.dx) * direction.dx) +
            ((point.dy - piece.from.dy) * direction.dy)) /
        direction.distanceSquared;

    return (along >= 0) &&
        (along <= 1) &&
        _isSame(point, piece.from + (direction * along), samePlace);
  }

  /// Whether a line that goes from [a0] through [center] to [a1] goes from one
  /// side to the other of the one from [b0] through [center] to [b1]. It
  /// doesn't when they share a stretch.
  static bool _areSidesSwapped(
    Offset center,
    Offset a0,
    Offset a1,
    Offset b0,
    Offset b1,
  ) {
    final double start = (a0 - center).direction;

    double turnTo(Offset point) =>
        ((point - center).direction - start) % (2 * pi);

    final double end = turnTo(a1);
    final double turn0 = turnTo(b0);
    final double turn1 = turnTo(b1);

    for (final double turn in <double>[turn0, turn1]) {
      if ((turn < mpWallCheckSameDirectionAngle) ||
          (turn > (2 * pi) - mpWallCheckSameDirectionAngle) ||
          ((turn - end).abs() < mpWallCheckSameDirectionAngle)) {
        return false;
      }
    }

    return (turn0 < end) != (turn1 < end);
  }
}
