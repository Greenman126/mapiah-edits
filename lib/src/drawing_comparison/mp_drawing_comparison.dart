// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/auxiliary/th2_text_line_map.dart';
import 'package:mapiah/src/elements/mixins/mp_bounding_box_mixin.dart';
import 'package:mapiah/src/elements/mixins/th_is_parent_mixin.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:material_ui/material_ui.dart';

enum MPDifferenceKind { added, removed, changed }

/// What changed in an element that is in both versions.
enum MPChangeDetail { type, shape, options }

/// An element of one version of a drawing: a point, a line or an area.
class MPComparedElement {
  final String scrapName;
  final THElement element;

  /// What the file says of it, in the same words for the same thing.
  final String text;

  /// Its name for the user, such as _Floor step_.
  final String name;
  final String type;
  final String? id;

  /// The place of a point, or the line points.
  final List<Offset> positions;

  /// [positions] with the control points of the curves.
  final String shape;
  final Rect bounds;

  /// Its lines, and of an area those of its border, in canvas coordinates.
  final List<Path> paths;

  const MPComparedElement({
    required this.scrapName,
    required this.element,
    required this.text,
    required this.name,
    required this.type,
    required this.id,
    required this.positions,
    required this.shape,
    required this.bounds,
    required this.paths,
  });

  bool get isPoint => element is THPoint;
}

class MPDrawingDifference {
  /// In the earlier version, unless it was added since.
  final MPComparedElement? before;

  /// In the drawing now, unless it was removed.
  final MPComparedElement? after;
  final Set<MPChangeDetail> details;

  const MPDrawingDifference({
    this.before,
    this.after,
    this.details = const <MPChangeDetail>{},
  });

  MPDifferenceKind get kind => (before == null)
      ? MPDifferenceKind.added
      : ((after == null) ? MPDifferenceKind.removed : MPDifferenceKind.changed);

  /// The one to name it by.
  MPComparedElement get element => (after ?? before)!;

  /// The part of the drawing that has it, in both versions.
  Rect get bounds => (before == null)
      ? after!.bounds
      : ((after == null)
            ? before!.bounds
            : before!.bounds.expandToInclude(after!.bounds));
}

/// Finds what was added, removed and changed between two versions of a
/// drawing. Elements have no names of their own in the file, so those that
/// aren't the same are paired by ID, then by the line points they share, then
/// by how near they are.
abstract final class MPDrawingComparison {
  /// Points of the same type this near, as a part of the size of the drawing,
  /// are the same one moved.
  static const double _nearFactor = 0.04;

  /// Lines that share this part of their line points are the same one.
  static const double _sharedFactor = 0.34;

  static List<MPDrawingDifference> compare(
    MPDrawingCopy before,
    MPDrawingCopy after,
  ) {
    final List<MPComparedElement> olds = elementsOf(before);
    final List<MPComparedElement> news = elementsOf(after);

    _removeSame(olds, news);

    final List<MPDrawingDifference> differences = <MPDrawingDifference>[];
    final double near =
        _nearFactor *
        <double>[
          for (final MPDrawingCopy copy in <MPDrawingCopy>[before, after])
            if (copy.scraps.isNotEmpty) copy.boundsOf(copy.scraps).longestSide,
        ].fold<double>(0, (double a, double b) => (a > b) ? a : b);

    for (final double Function(MPComparedElement, MPComparedElement) likeness
        in <double Function(MPComparedElement, MPComparedElement)>[
          _sameID,
          _sharedPositions,
          (MPComparedElement a, MPComparedElement b) => _nearness(a, b, near),
        ]) {
      _pair(olds, news, differences, likeness);
    }

    differences.addAll(<MPDrawingDifference>[
      for (final MPComparedElement old in olds)
        MPDrawingDifference(before: old),
      for (final MPComparedElement element in news)
        MPDrawingDifference(after: element),
    ]);

    /// From the top of the drawing to its bottom, as one reads it.
    differences.sort(
      (MPDrawingDifference a, MPDrawingDifference b) =>
          b.bounds.center.dy.compareTo(a.bounds.center.dy),
    );

    return differences;
  }

  /// The points, lines and areas of [copy], in the order of the file.
  static List<MPComparedElement> elementsOf(MPDrawingCopy copy) {
    final TH2File th2File = copy.th2File;
    final (String text, TH2TextLineMap lineMap) = TH2FileWriter()
        .serializeWithLineMap(th2File, lineEnding: '\n');
    final List<String> lines = text.split('\n');

    return <MPComparedElement>[
      for (final THScrap scrap in copy.scraps)
        for (final THElement element in scrap.getChildren(th2File))
          if ((element is THPoint) ||
              (element is THLine) ||
              (element is THArea))
            _compared(
              copy,
              scrap,
              element,
              text: _textOf(element, th2File, lineMap, lines),
            ),
    ];
  }

  static String _textOf(
    THElement element,
    TH2File th2File,
    TH2TextLineMap lineMap,
    List<String> lines,
  ) {
    final Iterable<int> mpIDs = <int>[
      element.mpID,
      if (element is THIsParentMixin)
        for (final THElement child in (element as THIsParentMixin).getChildren(
          th2File,
        ))
          if (child is! THComment) child.mpID,
    ];

    return <String>[
      for (final int mpID in mpIDs)
        for (final int line in lineMap.ownLinesOf(mpID)) lines[line].trim(),
    ].join('\n');
  }

  static MPComparedElement _compared(
    MPDrawingCopy copy,
    THScrap scrap,
    THElement element, {
    required String text,
  }) {
    final TH2File th2File = copy.th2File;
    final List<THLine> outlines = switch (element) {
      final THLine line => <THLine>[line],
      final THArea area => <THLine>[
        for (final int mpID in area.getLineMPIDs(th2File))
          if (th2File.tryElementByMPID(mpID) case final THLine line) line,
      ],
      _ => const <THLine>[],
    };
    final (String name, String type) = switch (element) {
      final THPoint point => (
        MPTextToUser.getPointTypeSubtypeFromPoint(point),
        'point ${point.plaType} ${MPCommandOptionAux.getSubtype(point) ?? ''}',
      ),
      final THLine line => (
        MPTextToUser.getLineTypeSubtypeFromLine(line),
        'line ${line.plaType} ${MPCommandOptionAux.getSubtype(line) ?? ''}',
      ),
      final THArea area => (
        MPTextToUser.getAreaTypeSubtypeFromArea(area),
        'area ${area.plaType}',
      ),
      _ => ('', ''),
    };

    return MPComparedElement(
      scrapName: scrap.thID,
      element: element,
      text: text,
      name: name,
      type: type,
      id: MPCommandOptionAux.getID(element),
      positions: <Offset>[
        if (element is THPoint) element.position.coordinates,
        for (final THLine line in outlines)
          for (final THLineSegment segment in line.getLineSegments(th2File))
            segment.endPoint.coordinates,
      ],
      shape: <Object>[
        if (element is THPoint) element.position.coordinates,
        for (final THLine line in outlines)
          for (final THLineSegment segment in line.getLineSegments(th2File))
            if (segment is THBezierCurveLineSegment) ...<Object>[
              segment.controlPoint1X,
              segment.controlPoint1Y,
              segment.controlPoint2X,
              segment.controlPoint2Y,
              segment.endPoint.coordinates,
            ] else
              segment.endPoint.coordinates,
      ].join(' '),
      bounds: (outlines.isEmpty && (element is! THPoint))
          ? copy.boundsOf(<THScrap>[scrap])
          : copy.boundsOfElement(element as MPBoundingBoxMixin),
      paths: <Path>[for (final THLine line in outlines) _pathOf(line, th2File)],
    );
  }

  static Path _pathOf(THLine line, TH2File th2File) {
    final Path path = Path();
    bool isFirst = true;

    for (final THLineSegment segment in line.getLineSegments(th2File)) {
      if (isFirst) {
        path.moveTo(segment.x, segment.y);
        isFirst = false;
      } else if (segment is THBezierCurveLineSegment) {
        path.cubicTo(
          segment.controlPoint1X,
          segment.controlPoint1Y,
          segment.controlPoint2X,
          segment.controlPoint2Y,
          segment.x,
          segment.y,
        );
      } else {
        path.lineTo(segment.x, segment.y);
      }
    }

    return path;
  }

  /// Takes out of both lists the elements that both have.
  static void _removeSame(
    List<MPComparedElement> olds,
    List<MPComparedElement> news,
  ) {
    String keyOf(MPComparedElement element) =>
        '${element.scrapName}\n${element.text}';

    final Map<String, int> counts = <String, int>{};

    for (final MPComparedElement old in olds) {
      counts.update(keyOf(old), (int count) => count + 1, ifAbsent: () => 1);
    }

    final Map<String, int> same = <String, int>{};

    news.removeWhere((MPComparedElement element) {
      final String key = keyOf(element);
      final int count = counts[key] ?? 0;

      if (count == 0) {
        return false;
      }
      counts[key] = count - 1;
      same.update(key, (int count) => count + 1, ifAbsent: () => 1);

      return true;
    });
    olds.removeWhere((MPComparedElement old) {
      final String key = keyOf(old);
      final int count = same[key] ?? 0;

      if (count == 0) {
        return false;
      }
      same[key] = count - 1;

      return true;
    });
  }

  /// Moves to [differences] the pairs with a [likeness] over 0, the most alike
  /// first.
  static void _pair(
    List<MPComparedElement> olds,
    List<MPComparedElement> news,
    List<MPDrawingDifference> differences,
    double Function(MPComparedElement, MPComparedElement) likeness,
  ) {
    final List<(double, MPComparedElement, MPComparedElement)> pairs =
        <(double, MPComparedElement, MPComparedElement)>[
          for (final MPComparedElement old in olds)
            for (final MPComparedElement element in news)
              if ((old.element.elementType == element.element.elementType) &&
                  (old.scrapName == element.scrapName))
                if (likeness(old, element) case final double value
                    when value > 0)
                  (value, old, element),
        ]..sort(
          (
            (double, MPComparedElement, MPComparedElement) a,
            (double, MPComparedElement, MPComparedElement) b,
          ) => b.$1.compareTo(a.$1),
        );
    final Set<MPComparedElement> used = <MPComparedElement>{};

    for (final (_, MPComparedElement old, MPComparedElement element) in pairs) {
      if (used.contains(old) || used.contains(element)) {
        continue;
      }
      used.addAll(<MPComparedElement>[old, element]);
      differences.add(
        MPDrawingDifference(
          before: old,
          after: element,
          details: _detailsOf(old, element),
        ),
      );
    }
    olds.removeWhere(used.contains);
    news.removeWhere(used.contains);
  }

  static Set<MPChangeDetail> _detailsOf(
    MPComparedElement old,
    MPComparedElement element,
  ) {
    final bool isSameType = old.type == element.type;
    final bool isSameShape = old.shape == element.shape;

    return <MPChangeDetail>{
      if (!isSameType) MPChangeDetail.type,
      if (!isSameShape) MPChangeDetail.shape,
      if (isSameType && isSameShape) MPChangeDetail.options,
    };
  }

  static double _sameID(MPComparedElement a, MPComparedElement b) =>
      ((a.id != null) && (a.id == b.id)) ? 1 : 0;

  static double _sharedPositions(MPComparedElement a, MPComparedElement b) {
    if (a.positions.isEmpty || b.positions.isEmpty) {
      return 0;
    }

    final int shared = a.positions
        .toSet()
        .intersection(b.positions.toSet())
        .length;
    final double part =
        (2 * shared) / (a.positions.length + b.positions.length);

    /// Of two at the same place, the one of the same type.
    return (part >= _sharedFactor) ? (part + (a.type == b.type ? 1 : 0)) : 0;
  }

  static double _nearness(
    MPComparedElement a,
    MPComparedElement b,
    double limit,
  ) {
    if ((a.type != b.type) || a.positions.isEmpty || b.positions.isEmpty) {
      return 0;
    }

    final double distance = a.isPoint
        ? (a.positions.first - b.positions.first).distance
        : <double>[
            (a.bounds.topLeft - b.bounds.topLeft).distance,
            (a.bounds.bottomRight - b.bounds.bottomRight).distance,
          ].reduce((double x, double y) => (x > y) ? x : y);

    return 1 - (distance / limit);
  }
}
