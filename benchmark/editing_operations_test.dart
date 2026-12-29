// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda

/// Times the main operations of the drawing editor on given files, to find
/// what doesn't scale: `BENCH_FILES=a.th2,b.th2 flutter test
/// benchmark/editing_operations_test.dart`
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_zoom_to_fit_type.dart';
import 'package:mapiah/src/controllers/th2_file_edit_selection_controller.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/painters/helpers/mp_base_layers_painters_aux.dart';
import 'package:mapiah/src/painters/types/mp_canvas_recording.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:material_ui/material_ui.dart';

import '../test/th_test_aux.dart';

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();
  final int repetitions = int.parse(Platform.environment['BENCH_REPS'] ?? '3');
  final Map<String, List<double>> times = <String, List<double>>{};

  T timed<T>(String name, T Function() body) {
    final Stopwatch stopwatch = Stopwatch()..start();
    final T result = body();

    times
        .putIfAbsent(name, () => <double>[])
        .add(stopwatch.elapsedMicroseconds / 1000);

    return result;
  }

  for (final String path in Platform.environment['BENCH_FILES']!.split(',')) {
    test(path, () async {
      times.clear();
      mpLocator.appLocalizations = AppLocalizationsEn();

      final Uint8List bytes = File(path).readAsBytesSync();

      for (int repetition = 0; repetition < repetitions; repetition++) {
        mpLocator.mpGeneralController.reset();

        final Stopwatch loadStopwatch = Stopwatch()..start();
        final (TH2File parsed, bool _, List<String> errors) =
            await TH2FileParser().parse(path, fileBytes: bytes);

        times
            .putIfAbsent('parse', () => <double>[])
            .add(loadStopwatch.elapsedMicroseconds / 1000);
        expect(errors, isEmpty);
        timed('write', () => TH2FileWriter().serialize(parsed));
        timed(
          'write with line map',
          () => TH2FileWriter().serializeWithLineMap(
            parsed,
            includeEmptyLines: true,
            useOriginalRepresentation: true,
          ),
        );

        mpLocator.mpGeneralController.reset();

        final TH2FileEditController c = mpLocator.mpGeneralController
            .getTH2FileEditController(filename: path, fileBytes: bytes);

        loadStopwatch.reset();
        await c.load();
        times
            .putIfAbsent('open in the editor', () => <double>[])
            .add(loadStopwatch.elapsedMicroseconds / 1000);
        c.updateScreenSize(const Size(1600, 1000));
        timed(
          'zoom to fit (first bounding boxes)',
          () => c.zoomToFit(zoomFitToType: MPZoomToFitType.file),
        );

        final MPBaseLayersPaintersAux paintersAux = MPBaseLayersPaintersAux(
          th2FileEditController: c,
        );

        // ignore: invalid_use_of_visible_for_testing_member
        List<CustomPainter> build() => paintersAux.painters(
          ideBridgeController: null,
          onImageLoading: (_, _) {},
        );

        final List<CustomPainter> painters = timed('build painters', build);
        final MPCanvasRecording recording = MPCanvasRecording(
          painters: painters,
        );

        void record(double scale) => recording
            .pictureOf(
              area: c.th2File.getBoundingBox(c)!,
              canvasScale: scale,
              size: const Size(1600, 1000),
            )
            .dispose();

        timed('record drawing, first', () => record(c.canvasScale));
        timed('record drawing, again', () => record(c.canvasScale));

        final TH2File file = c.th2File;
        final THScrap scrap = file.scrapByMPID(c.activeScrapID);
        final List<THLine> lines = scrap.getLines(file).toList();
        final List<THPoint> points = scrap.getPoints(file).toList();
        final THLine middle = lines[lines.length ~/ 2];
        final Offset overLine = c.offsetCanvasToScreen(
          middle.getLineSegments(file).last.endPoint.coordinates,
        );
        final selection = c.selectionController;

        timed('build selectables', selection.getMPSelectableElements);
        timed('hover over nothing ×100, first', () {
          for (int i = 0; i < 100; i++) {
            selection.isOverSelectableElement(Offset(5.0 + i, 3));
          }
        });
        timed('hover across drawing ×100', () {
          for (int i = 0; i < 100; i++) {
            selection.isOverSelectableElement(Offset(16.0 * i, 10.0 * i));
          }
        });
        timed(
          'click',
          () => selection.getSelectableElementsClickedWithoutDialog(
            screenCoordinates: overLine,
            selectionType: THSelectionType.pla,
          ),
        );
        timed('update snap targets', c.snapController.updateSnapTargets);
        timed(
          'snap, first',
          () => c.snapController.getCanvasSnapedPositionFromScreenOffset(
            overLine,
          ),
        );
        timed('zoom in', () => c.zoomIn());
        timed('zoom out', () => c.zoomOut());

        final String before = TH2FileWriter().serialize(file);

        void check() =>
            expect(TH2FileWriter().serialize(file), before, reason: 'undo');

        /// One element.
        selection.setSelectedElements(<THElement>[middle], setState: true);
        timed('nudge one line', () {
          selection.setDragStartCoordinatesFromCanvasCoordinates(Offset.zero);
          c.moveScaleRotateElementController
            ..moveSelectedElementsToCanvasCoordinates(const Offset(5, 5))
            ..finalizeSelectedElementsTransform();
        });
        timed('undo nudge one line', c.undo);
        check();
        selection.setSelectedElements(<THElement>[
          file.lineByMPID(middle.mpID),
        ], setState: true);
        c.stateController.setState(MPTH2FileEditStateType.editSingleLine);
        timed(
          'line edit: end points',
          selection.updateSelectableEndAndControlPoints,
        );
        timed('line edit: select all end points', selection.selectAllEndPoints);
        timed('line edit: drag all end points, one move', () {
          selection.setDragStartCoordinatesFromCanvasCoordinates(Offset.zero);
          c.moveScaleRotateElementController
              .moveSelectedEndControlPointsToCanvasCoordinates(
                const Offset(5, 5),
              );
        });
        timed(
          'line edit: drop',
          c
              .moveScaleRotateElementController
              .finalizeSelectedEndControlPointsMove,
        );
        timed('undo line edit', c.undo);
        check();
        selection.deselectAllElements();
        selection.setSelectedElements(<THElement>[
          file.lineByMPID(middle.mpID),
        ], setState: true);
        timed('delete one line', selection.removeSelected);
        timed('undo delete one line', c.undo);
        check();

        /// Everything.
        timed('select all', selection.selectAllElements);
        timed('drag all, one move', () {
          selection.setDragStartCoordinatesFromCanvasCoordinates(Offset.zero);
          c.moveScaleRotateElementController
              .moveSelectedElementsToCanvasCoordinates(const Offset(5, 5));
        });
        timed(
          'drop all',
          () => c.moveScaleRotateElementController
              .finalizeSelectedElementsTransform(),
        );
        timed('undo move all', c.undo);
        check();
        selection.selectAllElements();
        timed('copy all', c.copyPasteController.copySelectedElements);
        timed('paste all', c.copyPasteController.pasteElements);
        timed('undo paste all', c.undo);
        check();
        selection.selectAllElements();
        timed(
          'simplify all lines',
          c.elementEditController.simplifySelectedLines,
        );
        if (TH2FileWriter().serialize(file) != before) {
          timed('undo simplify', c.undo);
        }
        check();
        selection.selectAllElements();
        timed('delete all', selection.removeSelected);
        timed('undo delete all', c.undo);
        check();
        if (points.isNotEmpty) {
          timed('deselect all', selection.deselectAllElements);
        }
      }

      /// Of the whole process, so only meaningful with a single file a run.
      times['peak memory (MB)'] = <double>[ProcessInfo.maxRss / (1 << 20)];

      // ignore: avoid_print
      print('## $path');
      times.forEach((String name, List<double> values) {
        values.sort();
        // ignore: avoid_print
        print(
          'BENCH|$path|$name|${values[values.length ~/ 2].toStringAsFixed(2)}',
        );
      });
    }, timeout: const Timeout(Duration(minutes: 20)));
  }
}
