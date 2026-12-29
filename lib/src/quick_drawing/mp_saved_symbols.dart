// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_area_type.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:meta/meta.dart';

/// A symbol with its options, ready to be drawn again.
@immutable
class MPSavedSymbol {
  static const int _noParentMPID = -1;

  /// These say which element it is or where it is, not how it is drawn.
  static const Set<THCommandOptionType> _ownOptions = <THCommandOptionType>{
    THCommandOptionType.close,
    THCommandOptionType.from,
    THCommandOptionType.id,
    THCommandOptionType.scrap,
    THCommandOptionType.station,
    THCommandOptionType.subtype,
  };

  final MPPLATypeSubtype symbol;

  /// Without the subtype, which is in [symbol].
  final Map<THCommandOptionType, THCommandOption> options;

  /// How it is stored. Two are the same when their keys are.
  final String key;

  factory MPSavedSymbol({
    required MPPLATypeSubtype symbol,
    required Iterable<THCommandOption> options,
  }) => MPSavedSymbol._(symbol, <THCommandOptionType, THCommandOption>{
    for (final THCommandOption option in options.sortedBy(
      (THCommandOption option) => option.type.name,
    ))
      if (!_ownOptions.contains(option.type))
        option.type: option.copyWith(
          parentMPID: _noParentMPID,
          originalLineInTH2File: '',
        ),
  });

  MPSavedSymbol._(this.symbol, this.options)
    : key = jsonEncode(<String, dynamic>{
        'pla': symbol.pla.name,
        'type': symbol.type,
        'subtype': symbol.subtype,
        'options': <Map<String, dynamic>>[
          for (final THCommandOption option in options.values) option.toMap(),
        ],
      });

  /// The symbol of [element], or null if it isn't a point, a line or an area
  /// of a type that Mapiah knows.
  static MPSavedSymbol? ofElement(THElement? element) {
    final (MPPLAType, String)? kind = switch (element) {
      THPoint(:final THPointType pointType)
          when pointType != THPointType.unknown =>
        (MPPLAType.point, pointType.name),
      THLine(:final THLineType lineType) when lineType != THLineType.unknown =>
        (MPPLAType.line, lineType.name),
      THArea(:final THAreaType areaType) when areaType != THAreaType.unknown =>
        (MPPLAType.area, areaType.name),
      _ => null,
    };

    if (kind == null) {
      return null;
    }

    return MPSavedSymbol(
      symbol: MPPLATypeSubtype(
        pla: kind.$1,
        type: kind.$2,
        subtype: MPCommandOptionAux.getSubtype(element!) ?? '',
      ),
      options: (element as THHasOptionsMixin).optionsMap.values,
    );
  }

  /// Null when [key] was written by another version and can't be read.
  static MPSavedSymbol? tryParse(String key) {
    try {
      final Map<String, dynamic> map = jsonDecode(key) as Map<String, dynamic>;
      final MPPLAType pla = MPPLAType.values.byName(map['pla'] as String);
      final String type = map['type'] as String;
      final List<Enum> types = switch (pla) {
        MPPLAType.point => THPointType.values,
        MPPLAType.line => THLineType.values,
        MPPLAType.area => THAreaType.values,
      };

      if (!types.any((Enum value) => value.name == type)) {
        return null;
      }

      return MPSavedSymbol(
        symbol: MPPLATypeSubtype(
          pla: pla,
          type: type,
          subtype: map['subtype'] as String,
        ),
        options: <THCommandOption>[
          for (final dynamic option in map['options'] as List<dynamic>)
            THCommandOption.fromMap(option as Map<String, dynamic>),
        ],
      );
    } catch (error) {
      mpLocator.mpLog.w('A saved symbol was not read: $key', error: error);

      return null;
    }
  }

  THElementType get elementType => switch (symbol.pla) {
    MPPLAType.point => THElementType.point,
    MPPLAType.line => THElementType.line,
    MPPLAType.area => THElementType.area,
  };

  String get name => MPTextToUser.getPLATypeSubtype(symbol);

  /// Only the values of the options, to tell similar symbols apart in little
  /// room.
  String get shortOptions => options.values
      .map((THCommandOption option) => option.specToFile().trim())
      .join(', ');

  String get longOptions => options.values
      .map(
        (THCommandOption option) =>
            '${MPTextToUser.getCommandOptionType(option.type)}: '
            '${option.specToFile().trim()}',
      )
      .join(', ');

  @override
  bool operator ==(Object other) =>
      (other is MPSavedSymbol) && (other.key == key);

  @override
  int get hashCode => key.hashCode;
}

/// The symbols the user saved with their options, the newest first.
class MPSavedSymbols {
  static const int maxCount = 24;

  /// Read it inside an `Observer`.
  static List<MPSavedSymbol> get all {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.Internal_SavedSymbols,
    );

    return <MPSavedSymbol>[
      for (final String key
          in mpLocator.mpSettingsController.getStringListWithDefault(
            MPSettingID.Internal_SavedSymbols,
          ))
        ?MPSavedSymbol.tryParse(key),
    ];
  }

  /// Makes [saved] the first one. The oldest ones go when there are too many.
  static void add(MPSavedSymbol saved) => _save(
    <MPSavedSymbol>[
      saved,
      ...all.where((MPSavedSymbol other) => other != saved),
    ].take(maxCount),
  );

  static void remove(MPSavedSymbol saved) =>
      _save(all.where((MPSavedSymbol other) => other != saved));

  static void _save(Iterable<MPSavedSymbol> symbols) =>
      mpLocator.mpSettingsController.setStringList(
        MPSettingID.Internal_SavedSymbols,
        symbols.map((MPSavedSymbol saved) => saved.key).toList(),
      );

  /// What would be saved of the selection: null unless a single element that
  /// can be saved is selected.
  static MPSavedSymbol? ofSelection(TH2FileEditController controller) {
    final Iterable<int> selected =
        controller.selectionController.mpSelectedElementsLogical.keys;

    return (selected.length == 1)
        ? MPSavedSymbol.ofElement(
            controller.th2File.tryElementByMPID(selected.first),
          )
        : null;
  }

  /// Gets the tool that draws [saved]. Its options go to each new element
  /// until another symbol or another kind of tool is chosen.
  static void use(TH2FileEditController controller, MPSavedSymbol saved) {
    controller.elementEditController.activatePLATypeSubtypeForNewElement(
      saved.symbol,
    );
    controller.defaultOptionsController.savedSymbolInUse = saved;
    controller.activeFocusNode.requestFocus();
  }
}
