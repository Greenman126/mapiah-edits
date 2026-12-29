// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';
import 'package:mapiah/src/quick_drawing/mp_stroke_tidy_aux.dart';

/// Points every 2 pixels along [path], moved as a shaky hand does: up to
/// [tremor] pixels, with waves of about 20.
List<Offset> _shaky(
  Offset Function(double t) path, {
  required double length,
  double tremor = 2.5,
}) {
  final int count = (length / 2).round();

  return <Offset>[
    for (int i = 0; i <= count; i++)
      path(i / count) +
          (((i == 0) || (i == count))
              ? Offset.zero
              : Offset(
                      math.sin(i * 0.61) + math.sin(i * 0.37 + 1),
                      math.cos(i * 0.53) + math.sin(i * 0.71 + 2),
                    ) *
                    (tremor / 2)),
  ];
}

List<THLineSegment> _tidy(
  List<Offset> points,
  MPLineFinish finish, {
  double pixel = 1,
}) => MPStrokeTidyAux.tidy(
  canvasPoints: points,
  finish: finish,
  pixel: pixel,
  lineMPID: 1,
  decimalPositions: 2,
)!;

List<Offset> _ends(List<THLineSegment> segments) => <Offset>[
  for (final THLineSegment segment in segments) segment.endPoint.coordinates,
];

List<Offset> _along(List<THLineSegment> segments) {
  final List<Offset> result = <Offset>[segments.first.endPoint.coordinates];

  for (final THLineSegment segment in segments.skip(1)) {
    final Offset a = result.last;
    final Offset d = segment.endPoint.coordinates;

    for (int i = 1; i <= 20; i++) {
      final double t = i / 20;
      final double u = 1 - t;

      result.add(
        (segment is THBezierCurveLineSegment)
            ? a * (u * u * u) +
                  segment.controlPoint1.coordinates * (3 * t * u * u) +
                  segment.controlPoint2.coordinates * (3 * t * t * u) +
                  d * (t * t * t)
            : Offset.lerp(a, d, t)!,
      );
    }
  }

  return result;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final MPLocator mpLocator = MPLocator();

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  tearDown(
    () => mpLocator.mpSettingsController.resetString(
      MPSettingID.Internal_FreehandLineFinish,
    ),
  );

  Offset arc(double t) =>
      Offset(200 * math.cos(math.pi * t), 200 * math.sin(math.pi * t));
  Offset corner(double t) =>
      (t < 0.5) ? Offset(400 * t, 0) : Offset(200, 400 * (t - 0.5));

  group('smooth', () {
    test('a shaky arc becomes a few curves close to the arc', () {
      final List<THLineSegment> line = _tidy(
        _shaky(arc, length: 628),
        MPLineFinish.smooth,
      );

      expect(line.length, lessThanOrEqualTo(8));
      expect(line.skip(1), everyElement(isA<THBezierCurveLineSegment>()));
      expect(_ends(line).first, arc(0));
      expect(_ends(line).last, arc(1));
      for (final Offset point in _along(line)) {
        expect(point.distance, closeTo(200, 4));
      }
    });

    test('curves meet without a corner', () {
      final List<THLineSegment> line = _tidy(
        _shaky(
          (double t) => Offset(600 * t, 80 * math.sin(t * math.pi * 4)),
          length: 900,
        ),
        MPLineFinish.smooth,
      );

      expect(line.length, greaterThan(2));
      for (int i = 2; i < line.length; i++) {
        final THBezierCurveLineSegment before =
            line[i - 1] as THBezierCurveLineSegment;
        final THBezierCurveLineSegment after =
            line[i] as THBezierCurveLineSegment;
        final Offset join = before.endPoint.coordinates;

        expect(
          math.cos(
            (join - before.controlPoint2.coordinates).direction -
                (after.controlPoint1.coordinates - join).direction,
          ),
          closeTo(1, 0.001),
        );
      }
    });

    test('a sharp corner stays, with a straight line at each side', () {
      final List<THLineSegment> line = _tidy(
        _shaky(corner, length: 400, tremor: 1.5),
        MPLineFinish.smooth,
      );

      expect(line, hasLength(3));
      expect(line, everyElement(isA<THStraightLineSegment>()));
      expect((_ends(line)[1] - const Offset(200, 0)).distance, lessThan(5));
    });

    test('a line that is almost straight becomes straight', () {
      final List<THLineSegment> line = _tidy(
        _shaky((double t) => Offset(300 * t, 100 * t), length: 316),
        MPLineFinish.smooth,
      );

      expect(_ends(line), const <Offset>[Offset.zero, Offset(300, 100)]);
    });

    test('a closed loop and a scribble that stays in place work', () {
      final List<THLineSegment> loop = _tidy(
        _shaky(
          (double t) => Offset(
            100 * math.cos(2 * math.pi * t),
            100 * math.sin(2 * math.pi * t),
          ),
          length: 628,
        ),
        MPLineFinish.smooth,
      );

      for (final Offset point in _along(loop)) {
        expect(point.distance, closeTo(100, 5));
      }
      for (final MPLineFinish finish in MPLineFinish.values) {
        for (final Offset point in _along(
          _tidy(const <Offset>[
            Offset.zero,
            Offset(1, 0),
            Offset(0, 1),
            Offset.zero,
          ], finish),
        )) {
          expect(point.isFinite, isTrue);
          expect(point.distance, lessThan(3));
        }
      }
    });
  });

  group('straight', () {
    test('only the corners stay', () {
      final List<THLineSegment> line = _tidy(
        _shaky(corner, length: 400),
        MPLineFinish.straight,
      );

      expect(line, hasLength(3));
      expect((_ends(line)[1] - const Offset(200, 0)).distance, lessThan(6));
      expect(_ends(line).last, const Offset(200, 200));
    });
  });

  test('the zoom does not change the result', () {
    final List<Offset> stroke = _shaky(arc, length: 628);

    for (final MPLineFinish finish in MPLineFinish.values.skip(1)) {
      final List<Offset> normal = _ends(_tidy(stroke, finish));
      final List<Offset> zoomed = _ends(
        _tidy(
          <Offset>[for (final Offset point in stroke) point / 50],
          finish,
          pixel: 1 / 50,
        ),
      );

      expect(zoomed, hasLength(normal.length));
      for (int i = 0; i < normal.length; i++) {
        expect((zoomed[i] * 50 - normal[i]).distance, lessThan(1e-6));
      }
    }
  });

  test('the tool finishes the line as chosen, in one undo step', () {
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditControllerForNewFile(
          scrapTHID: 'scrap-1',
          scrapOptions: const [],
          encoding: 'utf-8',
        );

    controller.setCanvasScale(1);

    List<THLineSegment> draw() {
      final List<Offset> stroke = _shaky(arc, length: 628);

      controller.freehandLineCreationController.startStroke(stroke.first);
      stroke
          .skip(1)
          .forEach(
            controller.freehandLineCreationController.appendStrokeSample,
          );
      controller.freehandLineCreationController.finishStroke(stroke.last);

      final THLine line = controller.th2File.getLines().first;
      final List<THLineSegment> segments = line.getLineSegments(
        controller.th2File,
      );

      controller.undo();
      expect(controller.th2File.getLines(), isEmpty);

      return segments;
    }

    expect(MPLineFinish.current, MPLineFinish.asDrawn);
    expect(draw(), everyElement(isA<THStraightLineSegment>()));

    MPLineFinish.current = MPLineFinish.smooth;
    expect(draw().skip(1), everyElement(isA<THBezierCurveLineSegment>()));

    MPLineFinish.current = MPLineFinish.straight;
    expect(draw(), everyElement(isA<THStraightLineSegment>()));
  });

  group('another choice right after a line', () {
    late TH2FileEditController controller;

    THLine line() => controller.th2File.getLines().single;
    List<THLineSegment> segments() =>
        line().getLineSegments(controller.th2File);
    void draw(double y) {
      final List<Offset> stroke = _shaky(
        (double t) => Offset(100 + (300 * t), y + (60 * math.sin(t * 6))),
        length: 500,
      );

      controller.freehandLineCreationController.startStroke(stroke.first);
      stroke
          .skip(1)
          .forEach(
            controller.freehandLineCreationController.appendStrokeSample,
          );
      controller.freehandLineCreationController.finishStroke(stroke.last);
    }

    setUp(() {
      controller = mpLocator.mpGeneralController
          .getTH2FileEditControllerForNewFile(
            scrapTHID: 'scrap-1',
            scrapOptions: const [],
            encoding: 'utf-8',
          );
      controller.setCanvasScale(1);
      MPLineFinish.current = MPLineFinish.smooth;
    });

    test('changes that line, which stays one undo step', () {
      draw(200);

      final Offset start = segments().first.endPoint.coordinates;

      for (final MPLineFinish finish in <MPLineFinish>[
        MPLineFinish.straight,
        MPLineFinish.asDrawn,
        MPLineFinish.smooth,
        MPLineFinish.straight,
      ]) {
        controller.freehandLineCreationController.finishAs(finish);
        expect(MPLineFinish.current, finish);
        expect(
          segments().skip(1),
          everyElement(
            (finish == MPLineFinish.smooth)
                ? isA<THBezierCurveLineSegment>()
                : isA<THStraightLineSegment>(),
          ),
        );
        expect(segments().first.endPoint.coordinates, start);
      }
      expect(controller.undoRedoController.undoCount, 1);

      controller.undo();
      expect(controller.th2File.getLines(), isEmpty);
      expect(controller.hasUndo, isFalse);

      controller.redo();
      expect(segments().skip(1), everyElement(isA<THStraightLineSegment>()));
    });

    test('leaves a line that was undone, and its redo, alone', () {
      draw(200);
      controller.undo();
      controller.freehandLineCreationController.finishAs(MPLineFinish.straight);
      expect(controller.th2File.getLines(), isEmpty);
      expect(controller.hasRedo, isTrue);

      controller.redo();
      expect(segments().skip(1), everyElement(isA<THBezierCurveLineSegment>()));
    });

    test('changes only the last of two lines', () {
      draw(200);

      final int first = line().mpID;

      draw(400);
      controller.freehandLineCreationController.finishAs(MPLineFinish.straight);

      final List<THLine> lines = controller.th2File.getLines().toList();

      expect(lines, hasLength(2));
      expect(lines.first.mpID, first);
      expect(
        lines.first.getLineSegments(controller.th2File).skip(1),
        everyElement(isA<THBezierCurveLineSegment>()),
      );
      expect(
        lines.last.getLineSegments(controller.th2File).skip(1),
        everyElement(isA<THStraightLineSegment>()),
      );
    });
  });
}
