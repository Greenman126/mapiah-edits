// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/commands/mp_undo_redo_command.dart';
import 'package:mapiah/src/commands/types/mp_command_description_type.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';

const Offset _from = Offset(1, 2);
const Offset _to = Offset(3, 4);

MPMovePointCommand _move({required Offset from, required Offset to}) =>
    MPMovePointCommand.forCWJM(
      pointMPID: 7,
      fromPosition: THPositionPart(coordinates: from),
      toPosition: THPositionPart(coordinates: to),
      fromOriginalLineInTH2File: '',
      toOriginalLineInTH2File: '',
    );

MPUndoRedoCommand _fromMaps() => MPUndoRedoCommand(
  mapUndo: _move(from: _to, to: _from).toMap(),
  mapRedo: _move(from: _from, to: _to).toMap(),
);

MPUndoRedoCommand _fromCommands() => MPUndoRedoCommand.fromCommands(
  undo: () => _move(from: _to, to: _from),
  redo: () => _move(from: _from, to: _to),
  type: MPCommandType.movePoint,
  descriptionType: MPMovePointCommand.defaultDescriptionType,
);

void main() {
  final Map<String, MPUndoRedoCommand Function()> kinds =
      <String, MPUndoRedoCommand Function()>{
        'maps': _fromMaps,
        'commands': _fromCommands,
      };

  for (final MapEntry<String, MPUndoRedoCommand Function()> kind
      in kinds.entries) {
    group('undo and redo made from ${kind.key}', () {
      test('build a new, equal command each time', () {
        final MPUndoRedoCommand command = kind.value();

        expect(command.undoCommand, _move(from: _to, to: _from));
        expect(command.redoCommand, _move(from: _from, to: _to));
        expect(command.undoCommand, isNot(same(command.undoCommand)));
        expect(command.redoCommand, isNot(same(command.redoCommand)));
      });

      test('have the maps of their commands, always the same ones', () {
        final MPUndoRedoCommand command = kind.value();

        expect(command.mapUndo, _move(from: _to, to: _from).toMap());
        expect(command.mapRedo, _move(from: _from, to: _to).toMap());
        expect(command.mapUndo, same(command.mapUndo));
      });

      test('are swapped when reversed, and back when reversed again', () {
        final MPUndoRedoCommand command = kind.value();
        final MPUndoRedoCommand reversed = command.reversed;

        expect(reversed.undoCommand, command.redoCommand);
        expect(reversed.redoCommand, command.undoCommand);
        expect(reversed.reversed.undoCommand, command.undoCommand);
      });

      test('a new description changes the undo only', () {
        final MPUndoRedoCommand command = kind.value();
        final MPUndoRedoCommand described = command.withUndoDescriptionType(
          MPCommandDescriptionType.moveLine,
        );

        expect(described.undoType, MPCommandType.movePoint);
        expect(
          described.undoDescriptionType,
          MPCommandDescriptionType.moveLine,
        );
        expect(
          described.undoCommand.descriptionType,
          MPCommandDescriptionType.moveLine,
        );
        expect(
          described.reversed.undoDescriptionType,
          MPMovePointCommand.defaultDescriptionType,
        );
        expect(described.redoCommand, command.redoCommand);
        expect(
          command.undoDescriptionType,
          MPMovePointCommand.defaultDescriptionType,
        );
      });
    });
  }
}
