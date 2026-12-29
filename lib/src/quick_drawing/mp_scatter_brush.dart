// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:collection';
import 'dart:math' as math;

import 'package:mapiah/main.dart';
import 'package:mapiah/src/commands/factories/mp_command_factory.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/commands/types/mp_command_description_type.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobx/mobx.dart';

/// How wide the brush is, in sizes of a symbol, so that it holds about as
/// many of them on any screen.
enum MPBrushWidth {
  narrow(radius: 0.7),
  medium(radius: 2),
  wide(radius: 4);

  final double radius;

  const MPBrushWidth({required this.radius});
}

/// How close the symbols are, in sizes of a symbol.
enum MPBrushDensity {
  sparse(spacing: 2),
  normal(spacing: 1.3),
  dense(spacing: 0.85);

  final double spacing;

  const MPBrushDensity({required this.spacing});
}

/// Scatters the symbol of the point tool along a stroke. While the stroke is
/// drawn, its symbols are only shown; at its end they are added to the
/// drawing, all in one undo step.
class MPScatterBrush {
  /// Enough for any stroke, and few enough to stay fast.
  static const int maxPointsPerStroke = 600;

  /// Tries to place a symbol at each step of the brush. More fill the gaps
  /// better, and take longer.
  static const int _triesPerStep = 14;
  static const double _stepBySpacing = 0.4;
  static const double _minStepByRadius = 0.2;
  static const int _maxStepsPerMove = 400;
  static const int _directions = 360;
  static const List<String> _sizes = <String>['s', 's', 'm', 'm', 'm', 'l'];

  /// These have something to say about one place, or need a value.
  static const Set<THPointType> _singleTypes = <THPointType>{
    THPointType.altitude,
    THPointType.continuation,
    THPointType.date,
    THPointType.dimensions,
    THPointType.entrance,
    THPointType.extra,
    THPointType.height,
    THPointType.label,
    THPointType.mapConnection,
    THPointType.passageHeight,
    THPointType.remark,
    THPointType.section,
    THPointType.station,
    THPointType.stationName,
    THPointType.unknown,
  };

  /// What lies on the floor in any direction. The others hang, stand or
  /// point somewhere.
  static const Set<THPointType> _looseTypes = <THPointType>{
    THPointType.blocks,
    THPointType.bones,
    THPointType.cavePearl,
    THPointType.clay,
    THPointType.crystal,
    THPointType.debris,
    THPointType.guano,
    THPointType.gypsum,
    THPointType.gypsumFlower,
    THPointType.mud,
    THPointType.pebbles,
    THPointType.raft,
    THPointType.sand,
    THPointType.treeTrunk,
    THPointType.vegetableDebris,
  };

  final TH2FileEditController _controller;
  final math.Random _random;

  final Observable<bool> _isOn = Observable<bool>(false);
  final Observable<int> _redrawTrigger = Observable<int>(0);

  final List<THPoint> _points = <THPoint>[];
  MPPointSpacing? _taken;
  Offset? _place;
  double _untilNextStep = 0;

  MPScatterBrush(this._controller, {math.Random? random})
    : _random = random ?? math.Random();

  /// Whether the user chose the brush. It only works with [isAvailable].
  bool get isOn => _isOn.value;

  set isOn(bool value) {
    abandonStroke();
    runInAction(() => _isOn.value = value);
  }

  bool get isPointToolInUse =>
      _controller.isAddElementMode &&
      (_controller.activeAddElementButton == MPButtonType.addPoint);

  /// Whether the point tool is in use, with a symbol that comes in numbers.
  bool get isAvailable =>
      isPointToolInUse && !_singleTypes.contains(_pointType);

  bool get isInUse => isOn && isAvailable;

  /// Turns the brush of the point tool on or off. A symbol that doesn't come
  /// in numbers, such as the station the tool starts with, gives way to
  /// blocks.
  void toggle() {
    final bool isTurningOn = !isInUse;

    if (isTurningOn && !isAvailable) {
      _controller.elementEditController.activatePLATypeSubtypeForNewElement(
        MPPLATypeSubtype(
          pla: MPPLAType.point,
          type: THPointType.blocks.name,
          subtype: '',
        ),
      );
    }
    isOn = isTurningOn;
  }

  THPointType get _pointType => THPointType.fromString(
    _controller.elementEditController.getPointTypeAndSubtypeForNewPoint().type,
  );

  static MPBrushWidth get width =>
      _settings.whereType<MPBrushWidth>().firstOrNull ?? MPBrushWidth.medium;

  static set width(MPBrushWidth value) => _store(value, density, isVaried);

  static MPBrushDensity get density =>
      _settings.whereType<MPBrushDensity>().firstOrNull ??
      MPBrushDensity.normal;

  static set density(MPBrushDensity value) => _store(width, value, isVaried);

  /// Whether the symbols have different sizes and directions.
  static bool get isVaried => !_storedSettings.contains(_sameName);

  static set isVaried(bool value) => _store(width, density, value);

  static const String _sameName = 'same';

  static List<String> get _storedSettings {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.Internal_ScatterBrush,
    );

    return mpLocator.mpSettingsController.getStringListWithDefault(
      MPSettingID.Internal_ScatterBrush,
    );
  }

  static Iterable<Enum> get _settings {
    final List<String> stored = _storedSettings;

    return <Enum>[
      ...MPBrushWidth.values,
      ...MPBrushDensity.values,
    ].where((Enum value) => stored.contains(value.name));
  }

  static void _store(
    MPBrushWidth width,
    MPBrushDensity density,
    bool isVaried,
  ) => mpLocator.mpSettingsController.setStringList(
    MPSettingID.Internal_ScatterBrush,
    <String>[width.name, density.name, if (!isVaried) _sameName],
  );

  /// Changes with every symbol added to the stroke.
  int get redrawTrigger => _redrawTrigger.value;

  bool get isPainting => _place != null;

  /// The symbols of the stroke being drawn.
  List<THPoint> get points => UnmodifiableListView<THPoint>(_points);

  /// The middle of the brush on the drawing, while a stroke is drawn.
  Offset? get place => _place;

  double get radiusOnCanvas => width.radius * _symbolSize;

  /// The symbols keep their size on the screen at any zoom.
  double get _symbolSize => _controller.scaleScreenToCanvas(
    mpLocator.mpSettingsController.getDoubleWithDefault(
          MPSettingID.TH2Edit_PointSymbolUnit,
        ) /
        _controller.devicePixelRatio,
  );

  double get _spacing => density.spacing * _symbolSize;

  void startStroke(Offset screenPosition) {
    abandonStroke();

    final THPointType pointType = _pointType;
    final MPPointSpacing taken = MPPointSpacing(_spacing);

    /// A second stroke fills what the first one left, and nothing else.
    for (final int mpID
        in _controller.th2File
            .scrapByMPID(_controller.activeScrapID)
            .childrenMPIDs) {
      final THElement element = _controller.th2File.elementByMPID(mpID);

      if ((element is THPoint) && (element.pointType == pointType)) {
        taken.add(element.position.coordinates);
      }
    }
    _taken = taken;
    _place = _controller.offsetScreenToCanvas(screenPosition);
    _untilNextStep = _step;

    /// The place touched comes first, so that a tap puts one there if there
    /// is room.
    _tryToAdd(_place!);
    _scatterAround(_place!);
    _redraw();
  }

  void continueStroke(Offset screenPosition) {
    final Offset? start = _place;

    if (start == null) {
      return;
    }

    final Offset end = _controller.offsetScreenToCanvas(screenPosition);
    final double length = (end - start).distance;

    if (length == 0) {
      return;
    }

    final double step = math.max(_step, length / _maxStepsPerMove);
    double walked = _untilNextStep;

    while (walked <= length) {
      _scatterAround(Offset.lerp(start, end, walked / length)!);
      walked += step;
    }
    _untilNextStep = walked - length;
    _place = end;
    _redraw();
  }

  void finishStroke(Offset screenPosition) {
    if (!isPainting) {
      return;
    }
    continueStroke(screenPosition);

    final List<THPoint> points = _points.toList();
    final MPPLATypeSubtype symbol = _controller.elementEditController
        .getPointTypeAndSubtypeForNewPoint();

    abandonStroke();
    if (points.isEmpty) {
      return;
    }

    final int positionInParent = _controller.elementEditController
        .newElementPositionInActiveScrap();

    _controller.execute(
      MPCommandFactory.multipleCommandsFromList(
        commandsList: <MPCommand>[
          for (final THPoint point in points)
            MPAddPointCommand(
              newPoint: point,
              pointPositionInParent: positionInParent,
              posCommand: null,
            ),
        ],
        descriptionType: MPCommandDescriptionType.addElements,
        completionType:
            MPMultipleElementsCommandCompletionType.elementsListChanged,
      ),
    );
    _controller.elementEditController
      ..setInsertionAnchor(points.last.mpID)
      ..setUsedPointType(pointType: symbol.type, pointSubtype: symbol.subtype);
    _controller.triggerNonSelectedElementsRedraw();
  }

  /// Forgets the stroke being drawn, if any.
  void abandonStroke() {
    if (!isPainting) {
      return;
    }
    _points.clear();
    _taken = null;
    _place = null;
    _redraw();
  }

  double get _step =>
      math.max(_spacing * _stepBySpacing, radiusOnCanvas * _minStepByRadius);

  void _scatterAround(Offset middle) {
    final double radius = radiusOnCanvas;

    for (int i = 0; i < _triesPerStep; i++) {
      _tryToAdd(
        middle +
            Offset.fromDirection(
              _random.nextDouble() * 2 * math.pi,
              math.sqrt(_random.nextDouble()) * radius,
            ),
      );
    }
  }

  void _tryToAdd(Offset place) {
    if ((_points.length < maxPointsPerStroke) && _taken!.addIfFree(place)) {
      _points.add(_newPoint(place));
    }
  }

  THPoint _newPoint(Offset place) {
    final MPPLATypeSubtype symbol = _controller.elementEditController
        .getPointTypeAndSubtypeForNewPoint();
    final THPoint point = THPoint.pointTypeFromString(
      parentMPID: _controller.activeScrapID,
      pointTypeString: symbol.type,
      position: THPositionPart(
        coordinates: place,
        decimalPositions: _controller.currentDecimalPositions,
      ),
    );
    final int mpID = point.mpID;

    if (isVaried) {
      if (_looseTypes.contains(point.pointType)) {
        point.addUpdateOption(
          THOrientationCommandOption.fromStringWithParentMPID(
            parentMPID: mpID,
            azimuth: _random.nextInt(_directions).toString(),
          ),
        );
      }

      final String size = _sizes[_random.nextInt(_sizes.length)];

      if (size != 'm') {
        point.addUpdateOption(
          THPLScaleCommandOption.sizeAsNamedWithParentMPID(
            parentMPID: mpID,
            textScaleSize: size,
          ),
        );
      }
    }

    /// What the user chose wins over chance.
    for (final THCommandOption option
        in _controller.defaultOptionsController.getApplicableDefaults(
          elementType: THElementType.point,
          typeString: symbol.type,
        )) {
      if (option.type != THCommandOptionType.subtype) {
        point.addUpdateOption(option.copyWith(parentMPID: mpID));
      }
    }
    if (symbol.hasSubtype) {
      point.addUpdateOption(
        THSubtypeCommandOption(parentMPID: mpID, subtype: symbol.subtype),
      );
    }

    return point;
  }

  void _redraw() => runInAction(() => _redrawTrigger.value++);
}

/// Places at least [distance] from each other, found fast with a grid.
class MPPointSpacing {
  final double distance;
  final Map<(int, int), List<Offset>> _cells = <(int, int), List<Offset>>{};

  MPPointSpacing(this.distance);

  (int, int) _cellOf(Offset place) =>
      ((place.dx / distance).floor(), (place.dy / distance).floor());

  void add(Offset place) => (_cells[_cellOf(place)] ??= <Offset>[]).add(place);

  /// Returns whether there was room for [place].
  bool addIfFree(Offset place) {
    final (int x, int y) = _cellOf(place);

    for (int i = x - 1; i <= x + 1; i++) {
      for (int j = y - 1; j <= y + 1; j++) {
        for (final Offset other in _cells[(i, j)] ?? const <Offset>[]) {
          if ((other - place).distanceSquared < distance * distance) {
            return false;
          }
        }
      }
    }
    add(place);

    return true;
  }
}
