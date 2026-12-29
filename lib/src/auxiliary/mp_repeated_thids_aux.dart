// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/auxiliary/mp_create_thids_aux.dart';
import 'package:mapiah/src/auxiliary/th_id_aux.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/commands/types/mp_command_description_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';

/// Why an ID can't be given to an element with a repeated one.
enum MPRepeatedTHIDProblem {
  /// Therion doesn't accept it as an ID.
  invalid,

  /// Another element of the file has it, or is about to get it.
  taken,
}

/// Finds the Therion ids that several elements of a file have, and gives each
/// of those elements an id of its own. Therion refuses a file with repeated
/// ids.
class MPRepeatedTHIDsAux {
  const MPRepeatedTHIDsAux._();

  /// Each repeated id with the elements that have it, in the order they were
  /// read from the file.
  static List<({String thID, List<THElement> elements})> find(TH2File th2File) {
    return <({String thID, List<THElement> elements})>[
      for (final String thID in th2File.repeatedTHIDs)
        (
          thID: thID,
          elements: th2File
              .mpIDsByTHID(thID)
              .map(th2File.elementByMPID)
              .toList(),
        ),
    ];
  }

  /// An id for each element with a repeated one, by MPID: the first element
  /// of each id keeps it, and the others get it with a number after it that
  /// makes it new.
  static Map<int, String> suggestions(TH2File th2File) {
    final Map<int, String> suggested = <int, String>{};
    final Set<String> reservedTHIDs = <String>{};

    for (final String thID in th2File.repeatedTHIDs) {
      final List<int> mpIDs = th2File.mpIDsByTHID(thID);

      suggested[mpIDs.first] = thID;

      for (final int mpID in mpIDs.skip(1)) {
        final String newTHID = th2File.getNewTHID(
          prefix: '$thID-',
          reservedTHIDs: reservedTHIDs,
        );

        reservedTHIDs.add(newTHID);
        suggested[mpID] = newTHID;
      }
    }

    return suggested;
  }

  /// What is wrong with [thIDs], the ids chosen for the elements with a
  /// repeated one, by MPID. Empty when each of them can be given.
  static Map<int, MPRepeatedTHIDProblem> problems(
    TH2File th2File,
    Map<int, String> thIDs,
  ) {
    final Map<String, int> uses = <String, int>{};

    for (final String thID in thIDs.values) {
      uses[thID] = (uses[thID] ?? 0) + 1;
    }

    final Map<int, MPRepeatedTHIDProblem> problems =
        <int, MPRepeatedTHIDProblem>{};

    thIDs.forEach((int mpID, String thID) {
      if (!THIDAux.isExtKeyword(thID)) {
        problems[mpID] = MPRepeatedTHIDProblem.invalid;
      } else if ((uses[thID]! > 1) ||
          th2File
              .mpIDsByTHID(thID)
              .any((int other) => !thIDs.containsKey(other))) {
        problems[mpID] = MPRepeatedTHIDProblem.taken;
      }
    });

    return problems;
  }

  /// The command that gives each element of [planned] its new id, as one undo
  /// step; null when all of them already have it. The borders of the areas
  /// follow the lines they stand for.
  static MPCommand? changeTHIDs({
    required TH2File th2File,
    required List<MPPlannedTHID> planned,
  }) {
    const MPCommandDescriptionType descriptionType =
        MPCommandDescriptionType.fixRepeatedTHIDs;
    final List<MPCommand> commands = <MPCommand>[];

    for (final MPPlannedTHID item in planned) {
      final THElement element = item.element;

      if (th2File.thidByElement(element) == item.thID) {
        continue;
      }

      if (element is THScrap) {
        commands.add(
          MPEditScrapTHIDCommand(
            scrapMPID: element.mpID,
            newTHID: item.thID,
            newEndscrapTHID: _hasEndscrapTHID(th2File, element)
                ? THIDAux.endscrapID(item.thID)
                : null,
            descriptionType: descriptionType,
          ),
        );

        continue;
      }

      final MPCommand setTHIDCommand = MPSetOptionToElementCommand(
        toOption: THIDCommandOption.forCWJM(
          parentMPID: element.mpID,
          thID: item.thID,
          originalLineInTH2File: '',
        ),
        descriptionType: descriptionType,
      );

      commands.addAll(
        (element is THLine)
            ? _withAreaBorders(
                th2File: th2File,
                line: element,
                newTHID: item.thID,
                setTHIDCommand: setTHIDCommand,
                descriptionType: descriptionType,
              )
            : <MPCommand>[setTHIDCommand],
      );
    }

    return switch (commands.length) {
      0 => null,
      1 => commands.single,
      _ => MPMultipleElementsCommand.forCWJM(
        commandsList: commands,
        completionType: MPMultipleElementsCommandCompletionType.elementsEdited,
        descriptionType: descriptionType,
      ),
    };
  }

  static bool _hasEndscrapTHID(TH2File th2File, THScrap scrap) {
    return scrap.childrenMPIDs
        .map(th2File.elementByMPID)
        .whereType<THEndscrap>()
        .any((THEndscrap endscrap) => endscrap.scrapTHID.isNotEmpty);
  }

  /// [setTHIDCommand], between the commands that make the areas [line] is a
  /// border of name it by [newTHID].
  static List<MPCommand> _withAreaBorders({
    required TH2File th2File,
    required THLine line,
    required String newTHID,
    required MPCommand setTHIDCommand,
    required MPCommandDescriptionType descriptionType,
  }) {
    final List<MPCommand> removals = <MPCommand>[];
    final List<MPCommand> additions = <MPCommand>[];

    for (final int areaMPID in th2File.getAreaMPIDsByLineMPID(line.mpID)) {
      final THArea area = th2File.areaByMPID(areaMPID);
      final THAreaBorderTHID? border = area.areaBorderByLineMPID(
        line.mpID,
        th2File,
      );

      if (border == null) {
        continue;
      }

      removals.add(
        MPRemoveAreaBorderTHIDCommand(
          areaBorderTHIDMPID: border.mpID,
          preCommand: null,
          descriptionType: descriptionType,
        ),
      );
      additions.add(
        MPAddAreaBorderTHIDCommand(
          newAreaBorderTHID: border.copyWith(
            thID: newTHID,
            originalLineInTH2File: '',
          ),
          areaBorderTHIDPositionInParent: area.getChildPosition(border),
          posCommand: null,
          descriptionType: descriptionType,
        ),
      );
    }

    return <MPCommand>[...removals, setTHIDCommand, ...additions];
  }
}
