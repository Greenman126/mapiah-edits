// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
part of 'mp_command.dart';

class MPMultipleElementsCommand extends MPCommand {
  late final List<MPCommand> commandsList;
  final MPMultipleElementsCommandCompletionType completionType;

  static const MPCommandDescriptionType defaultDescriptionType =
      MPCommandDescriptionType.multipleElements;

  MPMultipleElementsCommand.forCWJM({
    required this.commandsList,
    required this.completionType,
    super.descriptionType = defaultDescriptionType,
  }) : super.forCWJM() {
    if (commandsList.length < 2) {
      throw ArgumentError('commandsList must contain at least two commands.');
    }
  }

  @override
  MPCommandType get type => MPCommandType.multipleElements;

  @override
  void _prepareUndoRedoInfo(TH2FileEditController th2FileEditController) {
    /// Each subcommand prepares its own when it is executed. It can't be done
    /// here for all of them: one may need an element that another one before it
    /// adds.
    _undoRedoInfo = {};
  }

  @override
  void _actualExecute(TH2FileEditController th2FileEditController) {
    th2FileEditController.executeMPCommandList(commandsList, completionType);
  }

  @override
  MPUndoRedoCommand _createUndoRedoCommand(
    TH2FileEditController th2FileEditController,
  ) {
    final List<MPUndoRedoCommand> undoRedoCommands = commandsList
        .map(
          (MPCommand command) =>
              command.getUndoRedoCommand(th2FileEditController),
        )
        .toList();

    return MPUndoRedoCommand(
      mapRedo: _toMapWith(
        undoRedoCommands
            .map((MPUndoRedoCommand command) => command.mapRedo)
            .toList(),
      ),
      mapUndo: _toMapWith(
        undoRedoCommands.reversed
            .map((MPUndoRedoCommand command) => command.mapUndo)
            .toList(),
      ),
    );
  }

  /// If the subcommands have already been executed, it is necessary to call
  /// manually the multiple command prepareUndoRedoInfo method to prepare
  /// its own the undo/redo information. The subcommands prepareUndoRedoInfo
  /// method has already been called.
  void prepareUndoRedoInfo(TH2FileEditController th2FileEditController) {
    _undoRedoInfo = {};
  }

  @override
  MPMultipleElementsCommand copyWith({
    List<MPCommand>? commandsList,
    MPMultipleElementsCommandCompletionType? completionType,
    MPCommandDescriptionType? descriptionType,
  }) {
    return MPMultipleElementsCommand.forCWJM(
      commandsList: commandsList ?? this.commandsList,
      completionType: completionType ?? this.completionType,
      descriptionType: descriptionType ?? this.descriptionType,
    );
  }

  factory MPMultipleElementsCommand.fromMap(Map<String, dynamic> map) {
    return MPMultipleElementsCommand.forCWJM(
      commandsList: (map['commandsList'] as List)
          .map((commandMap) => MPCommand.fromMap(commandMap))
          .toList(),
      completionType: MPMultipleElementsCommandCompletionType.values.byName(
        map['completionType'],
      ),
      descriptionType: MPCommandDescriptionType.values.byName(
        map['descriptionType'],
      ),
    );
  }

  factory MPMultipleElementsCommand.fromJson(String jsonString) {
    return MPMultipleElementsCommand.fromMap(jsonDecode(jsonString));
  }

  @override
  Map<String, dynamic> toMap() => _toMapWith(
    commandsList.map((MPCommand command) => command.toMap()).toList(),
  );

  /// The map of this command with the maps of its subcommands, which the undo
  /// and redo reuse: writing them again at each level of nested commands took
  /// most of the time of a change of many elements.
  Map<String, dynamic> _toMapWith(List<Map<String, dynamic>> commandMaps) =>
      super.toMap()..addAll(<String, dynamic>{
        'commandsList': commandMaps,
        'completionType': completionType.name,
      });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (!super.equalsBase(other)) return false;

    return other is MPMultipleElementsCommand &&
        other.completionType == completionType &&
        const ListEquality<MPCommand>().equals(
          other.commandsList,
          commandsList,
        );
  }

  @override
  int get hashCode => Object.hash(
    super.hashCode,
    DeepCollectionEquality().hash(commandsList),
    completionType,
  );
}

enum MPMultipleElementsCommandCompletionType {
  elementsEdited,
  elementsListChanged,
  lineSegmentsEdited,
  optionsEdited,
}
