// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/commands/mp_undo_redo_command.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

const String _drawing = 'test/auxiliary/unused/FrozenDeep.th2';

/// Fails when a line answers something else than a plain search through its
/// children.
void _expectLineIndexesRight(TH2File file) {
  for (final THLine line in file.getLines()) {
    final List<int> segments = line.childrenMPIDs
        .where((int mpID) => file.elementByMPID(mpID) is THLineSegment)
        .toList();

    expect(line.getLineSegmentMPIDs(file), segments);

    for (int i = 0; i < segments.length; i++) {
      expect(line.getLineSegmentIndexByMPID(segments[i], file), i);
      expect(
        line.getPreviousLineSegmentMPID(segments[i], file),
        (i == 0) ? null : segments[i - 1],
      );
    }
    expect(line.getLineSegmentIndexByMPID(line.mpID, file), -1);
  }
}

/// The map of a command is what its undo and redo are built from: the command
/// built from it must have the same map again.
void _expectMapsRight(MPUndoRedoCommand command) {
  const DeepCollectionEquality equality = DeepCollectionEquality();

  for (final Map<String, dynamic> map in <Map<String, dynamic>>[
    command.mapUndo,
    command.mapRedo,
  ]) {
    expect(equality.equals(MPCommand.fromMap(map).toMap(), map), isTrue);
  }
  expect(command.undoDescriptionType, command.undoCommand.descriptionType);
}

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();

  late TH2FileEditController controller;

  setUp(() async {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();

    final Uint8List bytes = File(_drawing).readAsBytesSync();

    controller = mpLocator.mpGeneralController.getTH2FileEditController(
      filename: _drawing,
      fileBytes: bytes,
    );
    await controller.load();
    controller.updateScreenSize(const Size(1600, 1000));
  });

  void move() {
    controller.selectionController.setDragStartCoordinatesFromCanvasCoordinates(
      Offset.zero,
    );
    controller.moveScaleRotateElementController
      ..moveSelectedElementsToCanvasCoordinates(const Offset(5, 7))
      ..finalizeSelectedElementsTransform();
  }

  final Map<String, void Function()> operations = <String, void Function()>{
    'move': move,
    'delete': () => controller.selectionController.removeSelected(),
    'paste': () => controller.copyPasteController.duplicateSelectedElements(),
    'simplify': () => controller.elementEditController.simplifySelectedLines(),
  };

  for (final MapEntry<String, void Function()> operation
      in operations.entries) {
    test('${operation.key} everything, undo, redo and undo', () {
      final TH2File file = controller.th2File;
      final String before = TH2FileWriter().serialize(file);

      controller.selectionController.selectAllElements();
      operation.value();

      final String after = TH2FileWriter().serialize(file);

      expect(after, isNot(before));
      _expectLineIndexesRight(file);
      _expectMapsRight(controller.undoRedoController.nextUndo!.command);

      controller.undo();
      expect(TH2FileWriter().serialize(file), before);
      _expectLineIndexesRight(file);

      controller.redo();
      expect(TH2FileWriter().serialize(file), after);
      _expectLineIndexesRight(file);

      controller.undo();
      expect(TH2FileWriter().serialize(file), before);
    });
  }

  test('move all the points of a line in the line edit state, and undo', () {
    final TH2File file = controller.th2File;
    final String before = TH2FileWriter().serialize(file);
    final THLine line = file.getLines().firstWhere(
      (THLine line) => line.getLineSegmentMPIDs(file).length > 8,
    );
    final int segmentCount = line.getLineSegmentMPIDs(file).length;
    final selection = controller.selectionController;

    selection.setSelectedElements(<THElement>[line], setState: true);
    controller.stateController.setState(MPTH2FileEditStateType.editSingleLine);
    selection
      ..updateSelectableEndAndControlPoints()
      ..selectAllEndPoints();
    expect(selection.selectedEndControlPoints, hasLength(segmentCount));

    selection.setDragStartCoordinatesFromCanvasCoordinates(Offset.zero);
    controller.moveScaleRotateElementController
      ..moveSelectedEndControlPointsToCanvasCoordinates(const Offset(5, 7))
      ..finalizeSelectedEndControlPointsMove();
    expect(TH2FileWriter().serialize(file), isNot(before));
    expect(selection.selectedEndControlPoints, hasLength(segmentCount));
    _expectLineIndexesRight(file);

    controller.undo();
    expect(TH2FileWriter().serialize(file), before);
    _expectLineIndexesRight(file);
  });
}
