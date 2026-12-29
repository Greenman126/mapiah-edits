// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_scrap_outline_aux.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/painters/helpers/mp_base_layers_painters_aux.dart';
import 'package:mapiah/src/painters/mp_clipped_painter.dart';
import 'package:mapiah/src/painters/th_elements_painter.dart';
import 'package:mapiah/src/painters/types/mp_canvas_recording.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobx/mobx.dart' as mobx;

import 'th_test_aux.dart';

const Size _screenSize = Size(400, 400);

/// A square room, 100 wide, whose wall has [options].
String _room(String options) =>
    '''
line wall $options
  0 0
  100 0
  100 100
  0 100
  0 0
endline''';

void main() {
  final bool isEnvironmentReady = THTestAux.ensureTestEnvironment();

  if (!isEnvironmentReady) {
    throw StateError('The test environment could not be initialized.');
  }

  final MPLocator mpLocator = MPLocator();

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_ClipAtScrapBorder,
      true,
    );
  });

  tearDown(() {
    mpLocator.mpSettingsController.setBool(
      MPSettingID.TH2Edit_ClipAtScrapBorder,
      false,
    );
  });

  Future<TH2FileEditController> open(String content) async {
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(
          filename: '/tmp/mapiah-t4278.th2',
          fileBytes: Uint8List.fromList(
            utf8.encode('encoding utf-8\nscrap s1\n$content\nendscrap\n'),
          ),
        );

    await controller.load();
    expect(controller.isBroken, isFalse);
    controller.devicePixelRatio = 1.0;
    controller.updateScreenSize(_screenSize);
    controller.setCanvasScale(2.0);
    controller.centerCanvasOn(const Offset(50, 50));
    controller.setActiveScrap(controller.th2File.mpIDByTHID('s1')!);

    return controller;
  }

  Future<MPScrapOutline?> outlineOf(String content) async {
    final TH2File th2File = (await open(content)).th2File;

    return MPScrapOutlineAux.outlineOf(
      th2File.getScraps().single,
      th2File: th2File,
    );
  }

  group('the outline', () {
    /// Points inside and outside, for each scrap.
    final Map<String, (String, List<Offset>, List<Offset>)> cases =
        <String, (String, List<Offset>, List<Offset>)>{
          'of a closed wall': (
            _room(''),
            <Offset>[const Offset(50, 50), const Offset(1, 99)],
            <Offset>[const Offset(-1, 50), const Offset(50, 101)],
          ),
          'of a wall with -close on': (
            'line wall -close on\n  0 0\n  100 0\n  100 100\n  5 7\nendline',
            <Offset>[const Offset(75, 50)],
            <Offset>[const Offset(25, 50)],
          ),
          'of an open wall is closed with a straight line': (
            'line wall\n  0 0\n  100 0\n  100 100\nendline',
            <Offset>[const Offset(75, 50)],
            <Offset>[const Offset(25, 50)],
          ),
          'joins two walls drawn the same way': (
            'line wall\n  0 0\n  100 0\nendline\n'
                'line wall\n  0 100\n  100 100\nendline',
            <Offset>[
              const Offset(50, 50),
              const Offset(2, 50),
              const Offset(98, 50),
            ],
            <Offset>[const Offset(-2, 50), const Offset(102, 50)],
          ),
          'has the curves of the walls': (
            'line wall\n  0 0\n  0 100 100 100 100 0\nendline',
            <Offset>[const Offset(50, 70)],
            <Offset>[const Offset(50, 80), const Offset(5, 70)],
          ),
          'leaves out a pillar, drawn either way': (
            '${_room('')}\n'
                'line wall -outline in\n  20 20\n  20 40\n  40 40\n  40 20\n'
                '  20 20\nendline\n'
                'line wall -outline in\n  60 20\n  80 20\n  80 40\n  60 40\n'
                '  60 20\nendline',
            <Offset>[const Offset(50, 30), const Offset(10, 10)],
            <Offset>[const Offset(30, 30), const Offset(70, 30)],
          ),
          'of two separate rooms': (
            '${_room('')}\nline wall\n  200 0\n  300 0\n  300 100\n  200 0\n'
                'endline',
            <Offset>[const Offset(50, 50), const Offset(280, 50)],
            <Offset>[const Offset(150, 50)],
          ),
          'has other lines with -outline out, and not walls with none': (
            'line border -outline out\n  0 0\n  100 0\n  100 100\n  0 0\n'
                'endline\nline wall -outline none\n  0 0\n  0 100\n  100 100\n'
                '  0 0\nendline',
            <Offset>[const Offset(75, 50)],
            <Offset>[const Offset(25, 50)],
          ),
        };

    for (final MapEntry<String, (String, List<Offset>, List<Offset>)> entry
        in cases.entries) {
      test(entry.key, () async {
        final (String content, List<Offset> inside, List<Offset> outside) =
            entry.value;
        final MPScrapOutline outline = (await outlineOf(content))!;

        for (final Offset point in inside) {
          expect(outline.path.contains(point), isTrue, reason: '$point');
        }
        for (final Offset point in outside) {
          expect(outline.path.contains(point), isFalse, reason: '$point');
        }
      });
    }

    test('is null without walls', () async {
      expect(await outlineOf('line pit\n  0 0\n  9 9\nendline'), isNull);
    });

    test('tells what is all inside, all outside or at the border', () async {
      final MPScrapOutline outline = (await outlineOf(_room('')))!;

      expect(outline.isInside(const Rect.fromLTWH(10, 10, 80, 80)), isTrue);
      expect(outline.isInside(const Rect.fromLTWH(110, 10, 80, 80)), isFalse);
      expect(outline.isInside(const Rect.fromLTWH(-9, 40, 20, 20)), isNull);
      expect(outline.isInside(const Rect.fromLTWH(-9, -9, 200, 200)), isNull);
    });
  });

  test('clips the same elements as Therion', () async {
    final TH2FileEditController controller = await open('''
  point 0 0 debris -id y1
  point 0 0 mudcrack -id y2
  point 0 0 stalactite -id n1
  point 0 0 stalactite -clip on -id y3
  point 0 0 debris -clip off -id n2
  point 0 0 station -id n3
  point 0 0 label -text "a" -id n4
  line pit -id y4
    0 0
    9 9
  endline
  line arrow -id n5
    0 0
    9 9
  endline
  line water-flow -id n6
    0 0
    9 9
  endline
  line wall -id n7
    0 0
    9 9
  endline
  line wall -outline none -id y5
    0 0
    9 9
  endline
  line pit -clip off -id n8
    0 0
    9 9
  endline
  line wall -clip on -id y6
    0 0
    9 9
  endline
  line border -close on -id b1
    0 0
    9 9
    0 9
  endline
  area water -id y7
    b1
  endarea
  area water -clip off -id n9
    b1
  endarea''');
    final TH2File th2File = controller.th2File;
    const int clippedCount = 7;
    const int notClippedCount = 9;

    for (int i = 1; i <= clippedCount; i++) {
      expect(
        MPScrapOutlineAux.isClipped(th2File.elementByTHID('y$i')),
        isTrue,
        reason: 'y$i',
      );
    }
    for (int i = 1; i <= notClippedCount; i++) {
      expect(
        MPScrapOutlineAux.isClipped(th2File.elementByTHID('n$i')),
        isFalse,
        reason: 'n$i',
      );
    }
  });

  group('the drawing', () {
    /// Whether anything is drawn at [position], on the canvas.
    Future<bool> isDrawnAt(
      TH2FileEditController controller,
      List<CustomPainter> painters,
      Offset position,
    ) async {
      final ui.PictureRecorder recorder = ui.PictureRecorder();

      THElementsPainter(
        painters: painters,
        th2FileEditController: controller,
      ).paint(Canvas(recorder), _screenSize);

      final ui.Picture picture = recorder.endRecording();
      final int width = _screenSize.width.toInt();
      final ui.Image image = picture.toImageSync(
        width,
        _screenSize.height.toInt(),
      );
      final ByteData bytes = (await image.toByteData())!;
      final Offset onScreen = controller.offsetCanvasToScreen(position);
      const int reach = 3;
      bool isDrawn = false;

      for (int y = -reach; y <= reach; y++) {
        for (int x = -reach; x <= reach; x++) {
          final int pixel =
              ((onScreen.dy.round() + y) * width) + onScreen.dx.round() + x;

          isDrawn = isDrawn || (bytes.getUint32(pixel * 4) != 0);
        }
      }
      image.dispose();
      picture.dispose();

      return isDrawn;
    }

    const String pit = 'line pit -id p\n  -40 50\n  140 50\nendline';
    const Offset inside = Offset(50, 50);
    const Offset outside = Offset(130, 50);

    test('is cut off at the wall only with the setting', () async {
      final TH2FileEditController controller = await open('${_room('')}\n$pit');
      List<CustomPainter> painters() =>
          MPBaseLayersPaintersAux(th2FileEditController: controller)
              .painters(ideBridgeController: null, onImageLoading: (_, _) {});

      expect(await isDrawnAt(controller, painters(), inside), isTrue);
      expect(await isDrawnAt(controller, painters(), outside), isFalse);

      controller.toggleClipAtScrapBorderSetting();
      expect(painters().whereType<MPClippedPainter<CustomPainter>>(), isEmpty);
      expect(await isDrawnAt(controller, painters(), outside), isTrue);
    });

    test('of an inactive scrap is cut off at its own wall', () async {
      final TH2FileEditController controller = await open(
        'endscrap\nscrap s2\n${_room('')}\n$pit',
      );
      final List<CustomPainter> painters =
          MPBaseLayersPaintersAux(th2FileEditController: controller)
              .painters(ideBridgeController: null, onImageLoading: (_, _) {})
              .whereType<MPClippedPainter<CustomPainter>>()
              .toList();

      expect(painters, hasLength(1));
      expect(await isDrawnAt(controller, painters, inside), isTrue);
      expect(await isDrawnAt(controller, painters, outside), isFalse);
    });

    test('has the elements before, between and after the clipped ones in '
        'full', () async {
      final TH2FileEditController controller = await open('''
${_room('')}
line arrow
  -40 20
  140 20
endline
line pit
  -40 35
  140 35
endline
line pit
  -40 50
  140 50
endline
line arrow
  -40 65
  140 65
endline
line pit
  -40 80
  140 80
endline
line arrow
  -40 95
  140 95
endline''');
      final List<CustomPainter> painters = MPBaseLayersPaintersAux(
        th2FileEditController: controller,
      ).painters(ideBridgeController: null, onImageLoading: (_, _) {});

      for (final (double y, bool isWhole) in <(double, bool)>[
        (20, true),
        (35, false),
        (50, false),
        (65, true),
        (80, false),
        (95, true),
      ]) {
        expect(await isDrawnAt(controller, painters, Offset(50, y)), isTrue);
        expect(
          await isDrawnAt(controller, painters, Offset(130, y)),
          isWhole,
          reason: 'y $y',
        );
      }
    });

    test('follows a wall that moves, and back with undo', () async {
      final TH2FileEditController controller = await open(
        '${_room('-id w')}\n$pit',
      );
      late MPCanvasRecording recording;

      addTearDown(
        mobx.autorun((_) {
          recording = controller.baseLayersRecordingAux.recording;
        }).call,
      );

      expect(await isDrawnAt(controller, recording.painters, outside), isFalse);

      controller.selectionController.setSelectedElements(<THElement>[
        controller.th2File.elementByTHID('w'),
      ], setState: true);
      controller.moveScaleRotateElementController
        ..moveSelectedElementsToCanvasCoordinates(const Offset(60, 0))
        ..finalizeSelectedElementsTransform();
      expect(await isDrawnAt(controller, recording.painters, outside), isTrue);
      expect(
        await isDrawnAt(controller, recording.painters, const Offset(20, 50)),
        isFalse,
      );

      controller.undo();
      expect(await isDrawnAt(controller, recording.painters, outside), isFalse);
      expect(
        await isDrawnAt(controller, recording.painters, const Offset(20, 50)),
        isTrue,
      );
    });
  });
}
