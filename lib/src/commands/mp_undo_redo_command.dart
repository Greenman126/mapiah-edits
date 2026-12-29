// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/commands/types/mp_command_description_type.dart';

/// How to undo and to redo a change.
///
/// It holds either the maps of the two commands or, see
/// [MPUndoRedoCommand.fromCommands], what builds them. Most changes are never
/// undone and few of their maps are ever read, and writing the maps took half
/// of the time of moving many elements.
class MPUndoRedoCommand {
  final MPCommand Function()? _buildUndo;
  final MPCommand Function()? _buildRedo;

  /// The type of [undoCommand], without building the command.
  final MPCommandType undoType;

  /// The description type of [undoCommand], without building the command: for
  /// a change of many elements, it takes as long as the change itself.
  final MPCommandDescriptionType undoDescriptionType;

  final MPCommandType _redoType;
  final MPCommandDescriptionType _redoDescriptionType;

  Map<String, dynamic>? _mapUndo;
  Map<String, dynamic>? _mapRedo;

  MPUndoRedoCommand({
    required Map<String, dynamic> mapUndo,
    required Map<String, dynamic> mapRedo,
  }) : _buildUndo = null,
       _buildRedo = null,
       _mapUndo = mapUndo,
       _mapRedo = mapRedo,
       undoType = _typeOf(mapUndo),
       undoDescriptionType = _descriptionTypeOf(mapUndo),
       _redoType = _typeOf(mapRedo),
       _redoDescriptionType = _descriptionTypeOf(mapRedo);

  /// [undo] and [redo] build the commands, both of [type] and
  /// [descriptionType]. They must build a new command each time, as executing
  /// one changes it, and only from what never changes: they can be called long
  /// after the change.
  MPUndoRedoCommand.fromCommands({
    required MPCommand Function() undo,
    required MPCommand Function() redo,
    required MPCommandType type,
    required MPCommandDescriptionType descriptionType,
  }) : _buildUndo = undo,
       _buildRedo = redo,
       undoType = type,
       undoDescriptionType = descriptionType,
       _redoType = type,
       _redoDescriptionType = descriptionType;

  MPUndoRedoCommand._({
    required MPCommand Function() undo,
    required MPCommand Function() redo,
    required this.undoType,
    required this.undoDescriptionType,
    required MPCommandType redoType,
    required MPCommandDescriptionType redoDescriptionType,
  }) : _buildUndo = undo,
       _buildRedo = redo,
       _redoType = redoType,
       _redoDescriptionType = redoDescriptionType;

  Map<String, dynamic> get mapUndo => _mapUndo ??= _buildUndo!().toMap();
  Map<String, dynamic> get mapRedo => _mapRedo ??= _buildRedo!().toMap();

  static MPCommandType _typeOf(Map<String, dynamic> map) =>
      MPCommandType.values.byName(map['commandType'] as String);

  static MPCommandDescriptionType _descriptionTypeOf(
    Map<String, dynamic> map,
  ) => MPCommandDescriptionType.values.byName(map['descriptionType'] as String);

  /// The command that undoes what this one redoes, and the reverse.
  MPUndoRedoCommand get reversed => (_buildUndo == null)
      ? MPUndoRedoCommand(mapUndo: mapRedo, mapRedo: mapUndo)
      : MPUndoRedoCommand._(
          undo: _buildRedo!,
          redo: _buildUndo,
          undoType: _redoType,
          undoDescriptionType: _redoDescriptionType,
          redoType: undoType,
          redoDescriptionType: undoDescriptionType,
        );

  /// This command with [undoCommand] described as [descriptionType].
  MPUndoRedoCommand withUndoDescriptionType(
    MPCommandDescriptionType descriptionType,
  ) {
    final MPCommand Function()? buildUndo = _buildUndo;

    return (buildUndo == null)
        ? copyWith(
            mapUndo: <String, dynamic>{
              ...mapUndo,
              'descriptionType': descriptionType.name,
            },
          )
        : MPUndoRedoCommand._(
            undo: () => buildUndo().copyWith(descriptionType: descriptionType),
            redo: _buildRedo!,
            undoType: undoType,
            undoDescriptionType: descriptionType,
            redoType: _redoType,
            redoDescriptionType: _redoDescriptionType,
          );
  }

  Map<String, dynamic> toMap() {
    return {'mapUndo': mapUndo, 'mapRedo': mapRedo};
  }

  factory MPUndoRedoCommand.fromMap(Map<String, dynamic> map) {
    return MPUndoRedoCommand(mapUndo: map['mapUndo'], mapRedo: map['mapRedo']);
  }

  factory MPUndoRedoCommand.fromJson(String jsonString) {
    return MPUndoRedoCommand.fromMap(jsonDecode(jsonString));
  }

  MPUndoRedoCommand copyWith({
    Map<String, dynamic>? mapUndo,
    Map<String, dynamic>? mapRedo,
  }) {
    return MPUndoRedoCommand(
      mapUndo: mapUndo ?? this.mapUndo,
      mapRedo: mapRedo ?? this.mapRedo,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is MPUndoRedoCommand &&
        other.mapUndo == mapUndo &&
        other.mapRedo == mapRedo;
  }

  @override
  int get hashCode => Object.hash(mapUndo, mapRedo);

  /// A new command that undoes the change.
  MPCommand get undoCommand => _buildUndo?.call() ?? MPCommand.fromMap(mapUndo);

  /// A new command that redoes the change.
  MPCommand get redoCommand => _buildRedo?.call() ?? MPCommand.fromMap(mapRedo);
}
