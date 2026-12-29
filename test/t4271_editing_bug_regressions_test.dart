// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

/// Bugs that the random sequences of t4270 found, each one with the shortest
/// sequence that showed it.
void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();
  late TH2FileEditController controller;

  Future<void> open(String elements) async {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
    controller = mpLocator.mpGeneralController.getTH2FileEditController(
      filename: 'bugs.th2',
      fileBytes: Uint8List.fromList(
        utf8.encode('encoding utf-8\nscrap s\n${elements}endscrap\n'),
      ),
    );
    await controller.load();
    controller.updateScreenSize(const Size(1600, 1000));
    expect(controller.isBroken, isFalse);
  }

  String text() => TH2FileWriter().serialize(controller.th2File);

  THLine line(String id) => controller.th2File.elementByTHID(id) as THLine;

  List<String?> lineIDs() => controller.th2File
      .getLines()
      .map(
        (THLine line) => (line.getOption(
          THCommandOptionType.id,
        ) as THIDCommandOption?)?.thID,
      )
      .toList();

  void select(Iterable<THElement> elements) => controller.selectionController
      .setSelectedElements(elements, setState: true);

  void editLineSelectingAllPoints(THLine line) {
    select(<THElement>[line]);
    controller.stateController.setState(MPTH2FileEditStateType.editSingleLine);
    controller.selectionController
      ..updateSelectableEndAndControlPoints()
      ..selectAllEndPoints();
  }

  /// Runs [change], and checks that undo and redo lead to the same texts.
  void changeAndUndo(void Function() change) {
    final String before = text();

    change();

    final String after = text();

    expect(after, isNot(before));
    controller.undo();
    expect(text(), before);
    controller.redo();
    expect(text(), after);
  }

  const String area =
      'line border -id b1\n0 0\n100 0\n100 100\n0 0\nendline\n'
      'line border -id b2\n0 0\n50 90\n100 100\nendline\n'
      'area water\nb1\nb2\nendarea\n';

  group('delete', () {
    test('an area together with its border lines, in any order', () async {
      for (final bool isAreaFirst in <bool>[true, false]) {
        await open(area);

        final List<THElement> elements = <THElement>[
          ...controller.th2File.getAreas(),
          ...controller.th2File.getLines(),
        ];

        select(isAreaFirst ? elements : elements.reversed.toList());
        changeAndUndo(() => controller.selectionController.removeSelected());
        expect(text(), isNot(contains('area')));
        expect(text(), isNot(contains('line')));
      }
    });

    test('all the border lines of an area also removes the area', () async {
      await open(area);
      select(controller.th2File.getLines().toList());
      changeAndUndo(() => controller.selectionController.removeSelected());
      expect(controller.th2File.getAreas(), isEmpty);
    });

    test('one of the border lines keeps the area', () async {
      await open(area);
      select(<THElement>[line('b1')]);
      changeAndUndo(() => controller.selectionController.removeSelected());
      expect(controller.th2File.getAreas(), hasLength(1));
    });

    test('all the points of a line removes the line, with undo', () async {
      await open('line wall -id w\n0 0\n10 0\n20 5\n30 9\nendline\n');
      editLineSelectingAllPoints(line('w'));
      changeAndUndo(
        () =>
            controller.elementEditController.applyRemoveSelectedLineSegments(),
      );
      expect(controller.th2File.getLines(), isEmpty);
    });
  });

  test('a new id of a line is the one that its area names', () async {
    await open(area);
    select(<THElement>[line('b1')]);
    changeAndUndo(
      () => controller.userInteractionController.prepareSetOption(
        option: THIDCommandOption.fromStringWithParentMPID(
          parentMPID: line('b1').mpID,
          thID: 'new',
        ),
        optionType: THCommandOptionType.id,
      ),
    );
    expect(text(), contains('area water\n    new\n    b2\n'));
  });

  test('delete a point with a distance that has a unit, with undo', () async {
    await open('point 1 2 extra -dist [10 ft]\n');
    select(controller.th2File.getPoints().toList());
    changeAndUndo(() => controller.selectionController.removeSelected());
  });

  group('a copy of a line', () {
    const String closedLine =
        'line wall -id w -close on\n0 0\n10 0\n20 5\n0 0\nendline\n';

    test('is the one that undo changes back', () async {
      await open(closedLine);
      select(<THElement>[line('w')]);
      controller.copyPasteController.duplicateSelectedElements();
      changeAndUndo(
        () => controller.elementEditController.toggleSelectedLinesCloseOption(),
      );
    });

    test('has options that name it', () async {
      await open(closedLine);
      select(<THElement>[line('w')]);
      controller.copyPasteController.duplicateSelectedElements();
      for (final THLine line in controller.th2File.getLines()) {
        expect(
          line.optionsMap.values.map(
            (THCommandOption option) => option.parentMPID,
          ),
          everyElement(line.mpID),
        );
      }
    });
  });

  group('new ids are not taken', () {
    test('by the parts of a split line', () async {
      await open(
        'line wall -id w\n0 0\n10 0\n20 5\nendline\n'
        'line wall -id w-1\n0 50\n10 50\nendline\n',
      );
      editLineSelectingAllPoints(line('w'));
      changeAndUndo(
        () => controller.splitMergeController
            .prepareSplitLineAtSelectedEndPoints(),
      );
      expect(lineIDs(), unorderedEquals(<String>['w-1', 'w-2', 'w-3']));
    });

    test('by another pasted line', () async {
      await open(
        'line wall -id w\n0 0\n10 0\nendline\n'
        'line wall -id w-1\n0 50\n10 50\nendline\n',
      );
      select(<THElement>[line('w'), line('w-1')]);
      controller.copyPasteController.copySelectedElements();
      select(<THElement>[line('w-1')]);
      controller.selectionController.removeSelected();
      changeAndUndo(() => controller.copyPasteController.pasteElements());
      expect(lineIDs().toSet(), hasLength(3));
    });
  });

  test('a line is not split at its first point', () async {
    await open('line wall -id w\n0 0\n10 0\n20 5\nendline\n');
    editLineSelectingAllPoints(line('w'));
    controller.splitMergeController.prepareSplitLineAtSelectedEndPoints();

    final Iterable<int> pointCounts = controller.th2File.getLines().map(
      (THLine line) => line.getLineSegmentMPIDs(controller.th2File).length,
    );

    expect(pointCounts, <int>[2, 2]);
  });

  test('a line with a single point has a finite bounding box', () async {
    await open('line wall -id w\n10 20\n30 40\nendline\n');
    controller.elementEditController.removeElement(
      line('w').getLineSegments(controller.th2File).last,
    );
    expect(
      line('w').calculateBoundingBox(controller),
      rectMoreOrLessEquals(const Rect.fromLTRB(10, 20, 10, 20)),
    );
  });

  group('two areas', () {
    String square(String id, double left, {bool isReversed = false}) {
      final List<String> corners = <String>[
        '$left 0',
        '${left + 100} 0',
        '${left + 100} 100',
        '$left 100',
        '$left 0',
      ];

      return 'line border -id $id\n'
          '${(isReversed ? corners.reversed : corners).join('\n')}\nendline\n'
          'area water\n$id\nendarea\n';
    }

    for (final bool isReversed in <bool>[false, true]) {
      test('on top of each other merge into the same one, with the second '
          'one reversed: $isReversed', () async {
        await open(square('b1', 0) + square('b2', 0, isReversed: isReversed));
        select(controller.th2File.getAreas().toList());
        changeAndUndo(
          () => controller.splitMergeController.prepareMergeAreas(),
        );
        expect(controller.th2File.getAreas(), hasLength(1));
        expect(
          controller.th2File.getLines().single.getBoundingBox(controller),
          rectMoreOrLessEquals(const Rect.fromLTRB(0, 0, 100, 100)),
        );
      });

      test('side by side lose the edge between them, with the second one '
          'reversed: $isReversed', () async {
        await open(square('b1', 0) + square('b2', 100, isReversed: isReversed));
        select(controller.th2File.getAreas().toList());
        changeAndUndo(
          () => controller.splitMergeController.prepareMergeAreas(),
        );

        final THLine border = controller.th2File.getLines().single;

        expect(
          border.getBoundingBox(controller),
          rectMoreOrLessEquals(const Rect.fromLTRB(0, 0, 200, 100)),
        );
        expect(border.getLineSegmentMPIDs(controller.th2File), hasLength(7));
      });
    }
  });
}
