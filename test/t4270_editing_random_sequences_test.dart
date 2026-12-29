// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_element_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_selection_controller.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

const String _drawing = '''encoding utf-8
scrap s1 -projection plan
point 10 20 station -name 1@a
point 40.5 -20.25 label -text "a ""b"" [c]"
line wall -id w1
  0 0
  100 0
  120 10 150 60 150 100
    smooth off
  150 200
    l-size 40
  100 220 50 220 0 200
endline
line wall:presumed -id w2 -close on
  -50 -50
  -20 -80 20 -80 50 -50
  80 0 80 50 50 80
  0 120 -40 100 -50 -50
endline
line slope -border on -reverse on
  0 100
  200 100
  200 180 120 160 0 100
endline
line border -id b1 -close on -visibility off
  30 30
  90 40
  60 90
  30 30
endline
area water
  b1
endarea
# a comment
line contour
  300 300
  310 320 330 340 340 300
  360 300
endline
endscrap
''';

/// How many sequences are tried. More of them can be tried by hand:
/// `FUZZ_ROUNDS=20 flutter test ...`.
final int _rounds = int.parse(Platform.environment['FUZZ_ROUNDS'] ?? '1');
final int _seed = int.parse(Platform.environment['FUZZ_SEED'] ?? '1');
const int _sequences = 60;
const int _operationsPerSequence = 12;
const int _stackLines = 12;

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();

  Future<TH2FileEditController> open() async {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();

    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(
          filename: 'random.th2',
          fileBytes: Uint8List.fromList(utf8.encode(_drawing)),
        );

    await controller.load();
    controller.updateScreenSize(const Size(1600, 1000));
    expect(controller.isBroken, isFalse);

    return controller;
  }

  void select(TH2FileEditController controller, math.Random random) {
    controller.stateController.setState(
      MPTH2FileEditStateType.selectEmptySelection,
    );

    final TH2File file = controller.th2File;
    final List<THElement> elements = <THElement>[
      ...file.getLines(),
      ...file.elements.values.whereType<THPoint>(),
      ...file.elements.values.whereType<THArea>(),
    ].where((THElement _) => random.nextInt(3) == 0).toList();

    if (elements.isEmpty) {
      controller.selectionController.selectAllElements();
    } else {
      controller.selectionController.setSelectedElements(
        elements,
        setState: true,
      );
    }
  }

  void editLine(TH2FileEditController controller, math.Random random) {
    final TH2FileEditSelectionController selection =
        controller.selectionController;
    final List<THLine> lines = controller.th2File.getLines().toList();

    if (lines.isEmpty) {
      return;
    }

    selection.setSelectedElements(<THElement>[
      lines[random.nextInt(lines.length)],
    ], setState: true);
    controller.stateController.setState(MPTH2FileEditStateType.editSingleLine);
    selection
      ..updateSelectableEndAndControlPoints()
      ..selectAllEndPoints();
  }

  final Map<String, void Function(TH2FileEditController, math.Random)>
  operations = <String, void Function(TH2FileEditController, math.Random)>{
    'move': (TH2FileEditController c, math.Random random) {
      c.selectionController.setDragStartCoordinatesFromCanvasCoordinates(
        Offset.zero,
      );
      c.moveScaleRotateElementController
        ..moveSelectedElementsToCanvasCoordinates(
          Offset(random.nextInt(90) - 45, random.nextDouble() * 1000),
        )
        ..finalizeSelectedElementsTransform();
    },
    'mirror horizontally': (TH2FileEditController c, _) =>
        c.moveScaleRotateElementController.mirrorSelectedElementsHorizontally(),
    'mirror vertically': (TH2FileEditController c, _) =>
        c.moveScaleRotateElementController.mirrorSelectedElementsVertically(),
    'delete': (TH2FileEditController c, _) =>
        c.selectionController.removeSelected(),
    'duplicate': (TH2FileEditController c, _) =>
        c.copyPasteController.duplicateSelectedElements(),
    'cut and paste': (TH2FileEditController c, _) {
      c.copyPasteController.cutSelectedElements();
      c.copyPasteController.pasteElements();
    },
    'close': (TH2FileEditController c, _) =>
        c.elementEditController.toggleSelectedLinesCloseOption(),
    'reverse': (TH2FileEditController c, _) =>
        c.elementEditController.toggleSelectedLinesReverseOption(),
    'border': (TH2FileEditController c, _) =>
        c.elementEditController.toggleSelectedLinesBorderOption(),
    'visibility': (TH2FileEditController c, _) =>
        c.elementEditController.toggleSelectedElementsVisibilityOption(),
    'smooth': (TH2FileEditController c, _) =>
        c.elementEditController.toggleSelectedLinesSmoothOption(),
    'simplify': (TH2FileEditController c, math.Random random) {
      c.elementEditController
        ..setLineSimplificationMethod(
          MPLineSimplificationMethod.values[random.nextInt(
            MPLineSimplificationMethod.values.length,
          )],
        )
        ..simplifySelectedLines()
        ..resetOriginalFileForLineSimplification();
    },
    'join': (TH2FileEditController c, _) =>
        c.splitMergeController.prepareJoinLinesAtCoincidingExtremities(),
    'split at crossings': (TH2FileEditController c, _) =>
        c.splitMergeController.prepareSplitLinesAtCrossings(),
    'merge areas': (TH2FileEditController c, _) =>
        c.splitMergeController.prepareMergeAreas(),
    'line edit: move points': (TH2FileEditController c, math.Random random) {
      editLine(c, random);
      c.selectionController.setDragStartCoordinatesFromCanvasCoordinates(
        Offset.zero,
      );
      c.moveScaleRotateElementController
        ..moveSelectedEndControlPointsToCanvasCoordinates(const Offset(7, -3))
        ..finalizeSelectedEndControlPointsMove();
    },
    'line edit: add points': (TH2FileEditController c, math.Random random) {
      editLine(c, random);
      c.elementEditController.applyAddLineSegmentsBetweenSelectedLineSegments();
    },
    'line edit: delete points': (TH2FileEditController c, math.Random random) {
      editLine(c, random);

      final List<int> mpIDs = c
          .selectionController
          .selectedEndControlPoints
          .keys
          .toList();

      c.selectionController.removeSelectedEndControlPointsByMPID(
        mpIDs.where((int _) => random.nextBool()).toList(),
      );
      c.elementEditController.applyRemoveSelectedLineSegments();
    },
    'line edit: split': (TH2FileEditController c, math.Random random) {
      editLine(c, random);
      c.splitMergeController.prepareSplitLineAtSelectedEndPoints();
    },
  };

  test('any sequence of changes can be undone and redone step by step, and '
      'each result can be saved and opened', () async {
    final math.Random random = math.Random(_seed);
    final List<String> failures = <String>[];

    for (int sequence = 0; sequence < _sequences * _rounds; sequence++) {
      final TH2FileEditController controller = await open();
      final Map<int, String> textAt = <int, String>{};
      final List<String> done = <String>[];

      String text() => TH2FileWriter().serialize(controller.th2File);

      textAt[0] = text();

      try {
        for (int i = 0; i < _operationsPerSequence; i++) {
          final MapEntry<
            String,
            void Function(TH2FileEditController, math.Random)
          >
          operation = operations.entries.elementAt(
            random.nextInt(operations.length),
          );

          done.add(operation.key);
          select(controller, random);
          if (controller
              .selectionController
              .mpSelectedElementsLogical
              .isEmpty) {
            continue;
          }
          operation.value(controller, random);
          textAt[controller.undoRedoController.undoCount] = text();

          final (
            TH2File _,
            bool isSuccessful,
            List<String> errors,
          ) = await TH2FileParser().parse(
            'saved.th2',
            fileBytes: Uint8List.fromList(utf8.encode(text())),
          );

          if (!isSuccessful) {
            throw StateError('Saved file is broken: $errors\n${text()}');
          }
        }

        final int count = controller.undoRedoController.undoCount;

        for (int turn = 0; turn < 2; turn++) {
          while (controller.undoRedoController.undoCount > 0) {
            controller.undo();

            final int now = controller.undoRedoController.undoCount;

            if (textAt.containsKey(now) && (text() != textAt[now])) {
              throw StateError(
                'Undo to $now:\n${text()}\ninstead of\n${textAt[now]}',
              );
            }
          }
          while (controller.undoRedoController.undoCount < count) {
            controller.redo();

            final int now = controller.undoRedoController.undoCount;

            if (textAt.containsKey(now) && (text() != textAt[now])) {
              throw StateError(
                'Redo to $now:\n${text()}\ninstead of\n${textAt[now]}',
              );
            }
          }
        }
      } catch (error, stack) {
        failures.add(
          '$sequence: ${done.join(', ')}\n$error\n'
          '${stack.toString().split('\n').take(_stackLines).join('\n')}',
        );
      }
    }

    expect(failures, isEmpty, reason: failures.join('\n\n'));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
