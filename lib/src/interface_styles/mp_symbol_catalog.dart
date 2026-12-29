// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_area_type.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';

enum MPSymbolGroupName {
  bordersAndWater,
  dripstone,
  equipment,
  floor,
  floorAndCeiling,
  formations,
  formationsAndRock,
  labelsAndSurvey,
  lifeAndHistory,
  mineralsAndIce,
  other,
  passageWalls,
  rockAndSediment,
  rockShapes,
  surveyAndLabels,
  waterAndAir,
  waterAndIce;

  String get label {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return switch (this) {
      bordersAndWater => texts.interfaceStyleGroupBordersAndWater,
      dripstone => texts.interfaceStyleGroupDripstone,
      equipment => texts.interfaceStyleGroupEquipment,
      floor => texts.interfaceStyleGroupFloor,
      floorAndCeiling => texts.interfaceStyleGroupFloorAndCeiling,
      formations => texts.interfaceStyleGroupFormations,
      formationsAndRock => texts.interfaceStyleGroupFormationsAndRock,
      labelsAndSurvey => texts.interfaceStyleGroupLabelsAndSurvey,
      lifeAndHistory => texts.interfaceStyleGroupLifeAndHistory,
      mineralsAndIce => texts.interfaceStyleGroupMineralsAndIce,
      other => texts.interfaceStyleGroupOther,
      passageWalls => texts.interfaceStyleGroupPassageWalls,
      rockAndSediment => texts.interfaceStyleGroupRockAndSediment,
      rockShapes => texts.interfaceStyleGroupRockShapes,
      surveyAndLabels => texts.interfaceStyleGroupSurveyAndLabels,
      waterAndAir => texts.interfaceStyleGroupWaterAndAir,
      waterAndIce => texts.interfaceStyleGroupWaterAndIce,
    };
  }
}

class MPSymbolGroup {
  final MPSymbolGroupName name;
  final List<MPPLATypeSubtype> symbols;

  String get title => name.label;

  const MPSymbolGroup(this.name, this.symbols);
}

/// Every symbol, in groups that don't change and in an order that doesn't
/// change, so that a hand learns where each one is (Scarr, Cockburn, Gutwin
/// and Bunt, CHI 2012).
class MPSymbolCatalog {
  static final List<MPSymbolGroup> lines = _groups(
    pla: MPPLAType.line,
    all: <String>[
      for (final THLineType type in THLineType.values)
        if (type != THLineType.unknown) type.name,
    ],
    groups: <MPSymbolGroupName, List<String>>{
      MPSymbolGroupName.passageWalls: <String>[
        'wall',
        'wall:presumed',
        'wall:bedrock',
        'wall:blocks',
        'wall:debris',
        'wall:clay',
        'wall:sand',
        'wall:pebbles',
        'wall:flowstone',
        'wall:moonmilk',
        'wall:ice',
        'wall:underlying',
        'wall:overlying',
        'wall:pit',
        'wall:unsurveyed',
        'wall:invisible',
      ],
      MPSymbolGroupName.floorAndCeiling: <String>[
        'rockBorder',
        'rockEdge',
        'floorStep',
        'ceilingStep',
        'slope',
        'contour',
        'pit',
        'pitch',
        'chimney',
        'pitChimney',
        'abyssEntrance',
        'overhang',
        'lowCeiling',
        'floorMeander',
        'ceilingMeander',
        'dripline',
        'gradient',
      ],
      MPSymbolGroupName.bordersAndWater: <String>[
        'border',
        'border:visible',
        'border:presumed',
        'border:temporary',
        'border:invisible',
        'waterFlow',
        'waterFlow:permanent',
        'waterFlow:intermittent',
        'waterFlow:conjectural',
      ],
      MPSymbolGroupName.formationsAndRock: <String>[
        'flowstone',
        'moonmilk',
        'rimstoneDam',
        'rimstonePool',
        'fault',
        'joint',
      ],
      MPSymbolGroupName.labelsAndSurvey: <String>[
        'label',
        'arrow',
        'section',
        'mapConnection',
        'survey',
        'survey:cave',
        'survey:surface',
      ],
      MPSymbolGroupName.equipment: <String>[
        'steps',
        'ropeLadder',
        'fixedLadder',
        'rope',
        'viaFerrata',
        'handrail',
        'walkway',
      ],
    },
  );

  static final List<MPSymbolGroup> points = _groups(
    pla: MPPLAType.point,
    all: <String>[
      for (final THPointType type in THPointType.values)
        if (type != THPointType.unknown) type.name,
    ],
    groups: <MPSymbolGroupName, List<String>>{
      MPSymbolGroupName.surveyAndLabels: <String>[
        'station',
        'station:temporary',
        'station:painted',
        'station:natural',
        'station:fixed',
        'stationName',
        'label',
        'remark',
        'section',
        'altitude',
        'height',
        'passageHeight',
        'dimensions',
        'date',
        'entrance',
        'continuation',
        'gradient',
        'narrowEnd',
        'lowEnd',
        'mapConnection',
        'photo',
        'audio',
        'extra',
      ],
      MPSymbolGroupName.rockAndSediment: <String>[
        'bedrock',
        'blocks',
        'debris',
        'pebbles',
        'sand',
        'clay',
        'mud',
        'mudcrack',
        'guano',
        'raft',
        'breakdownChoke',
        'clayChoke',
        'flowstoneChoke',
      ],
      MPSymbolGroupName.dripstone: <String>[
        'stalactite',
        'stalactites',
        'stalagmite',
        'stalagmites',
        'stalactiteStalagmite',
        'stalactitesStalagmites',
        'pillar',
        'pillars',
        'pillarWithCurtains',
        'pillarsWithCurtains',
        'curtain',
        'curtains',
        'sodaStraw',
        'flowstone',
        'helictite',
        'helictites',
        'popcorn',
        'wallCalcite',
        'rimstoneDam',
        'rimstonePool',
        'cavePearl',
        'raftCone',
        'disk',
        'discPillar',
        'discPillars',
        'discStalactite',
        'discStalactites',
        'discStalagmite',
        'discStalagmites',
        'volcano',
        'clayTree',
      ],
      MPSymbolGroupName.mineralsAndIce: <String>[
        'crystal',
        'aragonite',
        'gypsum',
        'gypsumFlower',
        'moonmilk',
        'ice',
        'icePillar',
        'iceStalactite',
        'iceStalagmite',
        'snow',
      ],
      MPSymbolGroupName.waterAndAir: <String>[
        'water',
        'waterFlow',
        'waterFlow:permanent',
        'waterFlow:intermittent',
        'waterFlow:paleo',
        'waterDrip',
        'spring',
        'sink',
        'airDraught',
        'airDraught:winter',
        'airDraught:summer',
        'airDraught:undefined',
      ],
      MPSymbolGroupName.rockShapes: <String>[
        'scallop',
        'flute',
        'karren',
        'anastomosis',
        'pendant',
        'borehole',
      ],
      MPSymbolGroupName.lifeAndHistory: <String>[
        'bat',
        'bones',
        'humanBones',
        'root',
        'seedGermination',
        'vegetableDebris',
        'treeTrunk',
        'archeoMaterial',
        'archeoExcavation',
        'paleoMaterial',
        'exVoto',
        'altar',
        'nameplate',
        'masonry',
      ],
      MPSymbolGroupName.equipment: <String>[
        'anchor',
        'rope',
        'ropeLadder',
        'fixedLadder',
        'steps',
        'bridge',
        'traverse',
        'viaFerrata',
        'handrail',
        'walkway',
        'camp',
        'dig',
        'gate',
        'danger',
        'electricLight',
        'noEquipment',
        'wheelchair',
        'noWheelchair',
      ],
    },
  );

  static final List<MPSymbolGroup> areas = _groups(
    pla: MPPLAType.area,
    all: <String>[
      for (final THAreaType type in THAreaType.values)
        if (type != THAreaType.unknown) type.name,
    ],
    groups: <MPSymbolGroupName, List<String>>{
      MPSymbolGroupName.waterAndIce: <String>['water', 'sump', 'ice', 'snow'],
      MPSymbolGroupName.floor: <String>[
        'sand',
        'debris',
        'blocks',
        'pebbles',
        'clay',
        'mudcrack',
        'bedrock',
      ],
      MPSymbolGroupName.formations: <String>[
        'flowstone',
        'moonmilk',
        'stalactite',
        'stalagmite',
        'stalactiteStalagmite',
        'pillar',
        'pillars',
        'pillarWithCurtains',
        'pillarsWithCurtains',
      ],
    },
  );

  static List<MPSymbolGroup> of(MPPLAType pla) => switch (pla) {
    MPPLAType.line => lines,
    MPPLAType.point => points,
    MPPLAType.area => areas,
  };

  static final List<MPPLATypeSubtype> all = <MPPLATypeSubtype>[
    for (final MPPLAType pla in kinds)
      for (final MPSymbolGroup group in of(pla)) ...group.symbols,
  ];

  /// Lines first: most of a scrap is lines.
  static const List<MPPLAType> kinds = <MPPLAType>[
    MPPLAType.line,
    MPPLAType.point,
    MPPLAType.area,
  ];

  static const int maxFavorites = 12;
  static const List<String> _defaultFavorites = <String>[
    'line/wall',
    'line/rockBorder',
    'line/floorStep',
    'line/pit',
    'line/slope',
    'area/water',
    'area/sand',
    'point/blocks',
    'point/stalactite',
    'point/stalagmite',
    'point/station',
    'point/waterFlow',
  ];

  /// The user's own few, each always in the same place: a list that
  /// reorders itself as it is used costs more than it saves (Gajos,
  /// Czerwinski, Tan and Weld, AVI 2006).
  static List<MPPLATypeSubtype> get favorites {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.Internal_FavoriteSymbols,
    );

    final List<String> saved = mpLocator.mpSettingsController
        .getStringListWithDefault(MPSettingID.Internal_FavoriteSymbols);
    final List<MPPLATypeSubtype> favorites = <MPPLATypeSubtype>[
      for (final String id in saved.isEmpty ? _defaultFavorites : saved)
        ?fromID(id),
    ];

    return favorites;
  }

  static bool isFavorite(MPPLATypeSubtype symbol) => favorites.contains(symbol);

  /// Adds [symbol] at the end or takes it out. At least one stays.
  static void toggleFavorite(MPPLATypeSubtype symbol) {
    final List<MPPLATypeSubtype> current = favorites;

    if (current.contains(symbol)) {
      if (current.length == 1) {
        return;
      }
      current.remove(symbol);
    } else {
      if (current.length >= maxFavorites) {
        return;
      }
      current.add(symbol);
    }
    mpLocator.mpSettingsController.setStringList(
      MPSettingID.Internal_FavoriteSymbols,
      current.map(idOf).toList(),
    );
  }

  static String idOf(MPPLATypeSubtype symbol) => symbol.hasSubtype
      ? '${symbol.pla.name}/${symbol.type}:${symbol.subtype}'
      : '${symbol.pla.name}/${symbol.type}';

  /// The symbol of [id], or null if there is none such.
  static MPPLATypeSubtype? fromID(String id) {
    for (final MPPLATypeSubtype symbol in all) {
      if (idOf(symbol) == id) {
        return symbol;
      }
    }

    return null;
  }

  static String nameOf(MPPLATypeSubtype symbol) =>
      MPTextToUser.getPLATypeSubtype(symbol);

  static String kindName(MPPLAType pla) => switch (pla) {
    MPPLAType.line => mpLocator.appLocalizations.interfaceStyleKindLines,
    MPPLAType.point => mpLocator.appLocalizations.interfaceStyleKindPoints,
    MPPLAType.area => mpLocator.appLocalizations.interfaceStyleKindAreas,
  };

  /// Those with all the words of [query] in their name, the ones that start
  /// with it first.
  static List<MPPLATypeSubtype> search(String query) {
    final List<String> words = query.toLowerCase().trim().split(RegExp(r'\s+'));
    final List<MPPLATypeSubtype> starting = <MPPLATypeSubtype>[];
    final List<MPPLATypeSubtype> others = <MPPLATypeSubtype>[];

    for (final MPPLATypeSubtype symbol in all) {
      final String name = nameOf(symbol).toLowerCase();
      final String text =
          '$name ${symbol.type.toLowerCase()} '
          '${kindName(symbol.pla).toLowerCase()}';

      if (words.every(text.contains)) {
        (name.startsWith(words.first) ? starting : others).add(symbol);
      }
    }

    return <MPPLATypeSubtype>[...starting, ...others];
  }

  /// The symbol the tool in use draws, or null when it draws none.
  static MPPLATypeSubtype? inUse(TH2FileEditController controller) =>
      switch (controller.activeAddElementButton) {
        MPButtonType.addArea => _known(
          controller.elementEditController.getAreaTypeAndSubtypeForNewArea(),
        ),
        MPButtonType.addLine || MPButtonType.addFreehandLine => _known(
          controller.elementEditController.getLineTypeAndSubtypeForNewLine(),
        ),
        MPButtonType.addPoint => _known(
          controller.elementEditController.getPointTypeAndSubtypeForNewPoint(),
        ),
        _ => null,
      };

  /// Gets the tool that draws [symbol].
  static void use(TH2FileEditController controller, MPPLATypeSubtype symbol) {
    controller.elementEditController.activatePLATypeSubtypeForNewElement(
      symbol,
    );
    if ((symbol.pla == MPPLAType.line) && MPStyleCommands.isFreehand) {
      controller.stateController.onButtonPressed(MPButtonType.addFreehandLine);
    }
    controller.activeFocusNode.requestFocus();
  }

  /// Gets the tool that draws [saved], with its options.
  static void useSaved(TH2FileEditController controller, MPSavedSymbol saved) {
    MPSavedSymbols.use(controller, saved);
    if ((saved.symbol.pla == MPPLAType.line) && MPStyleCommands.isFreehand) {
      controller.stateController.onButtonPressed(MPButtonType.addFreehandLine);
    }
  }

  static MPPLATypeSubtype _known(MPPLATypeSubtype symbol) {
    for (final MPPLATypeSubtype known in all) {
      if ((known.pla == symbol.pla) &&
          (known.subtype == symbol.subtype.trim()) &&
          (known.type.toLowerCase() ==
              symbol.type.replaceAll('-', '').toLowerCase())) {
        return known;
      }
    }

    return symbol;
  }

  static List<MPSymbolGroup> _groups({
    required MPPLAType pla,
    required List<String> all,
    required Map<MPSymbolGroupName, List<String>> groups,
  }) {
    final Set<String> listed = groups.values
        .expand((List<String> ids) => ids)
        .toSet();
    final List<String> others = all
        .where((String type) => !listed.contains(type))
        .toList();

    return <MPSymbolGroup>[
      for (final MapEntry<MPSymbolGroupName, List<String>> group
          in groups.entries)
        MPSymbolGroup(group.key, <MPPLATypeSubtype>[
          for (final String id in group.value) _symbol(pla, id),
        ]),
      if (others.isNotEmpty)
        MPSymbolGroup(MPSymbolGroupName.other, <MPPLATypeSubtype>[
          for (final String id in others) _symbol(pla, id),
        ]),
    ];
  }

  static MPPLATypeSubtype _symbol(MPPLAType pla, String id) {
    final List<String> parts = id.split(':');

    return MPPLATypeSubtype(
      pla: pla,
      type: parts.first,
      subtype: (parts.length > 1) ? parts[1] : '',
    );
  }
}
