// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:mapiah/src/quick_drawing/mp_scatter_brush.dart';
import 'package:mapiah/src/quick_drawing/mp_scatter_brush_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final MPLocator mpLocator = MPLocator();

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  tearDown(() {
    mpLocator.mpSettingsController.resetStringList(
      MPSettingID.Internal_ScatterBrush,
    );
  });

  void choose(TH2FileEditController controller, String type) =>
      controller.elementEditController.activatePLATypeSubtypeForNewElement(
        MPPLATypeSubtype(pla: MPPLAType.point, type: type, subtype: ''),
      );

  TH2FileEditController build({String type = 'blocks'}) {
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditControllerForNewFile(
          scrapTHID: 'scrap-1',
          scrapOptions: const [],
          encoding: 'utf-8',
        );

    controller.setCanvasScale(1);
    choose(controller, type);

    return controller;
  }

  List<THPoint> stroke(TH2FileEditController controller) {
    final MPScatterBrush brush =
        MPScatterBrush(controller, random: math.Random(1))
          ..isOn = true
          ..startStroke(const Offset(100, 100));

    for (double x = 110; x < 400; x += 10) {
      brush.continueStroke(Offset(x, 100));
    }
    brush.finishStroke(const Offset(400, 100));

    return controller.th2File.getPoints().toList();
  }

  test('a stroke fills its band, with room between the symbols', () {
    int? last;

    for (final MPBrushDensity density in MPBrushDensity.values) {
      MPScatterBrush.density = density;

      final TH2FileEditController controller = build();
      final List<Offset> places = <Offset>[
        for (final THPoint point in stroke(controller))
          controller.offsetCanvasToScreen(point.position.coordinates),
      ];

      /// 25 pixels is the size of a symbol.
      expect(places.length, greaterThan(last ?? 10));
      last = places.length;
      for (final Offset place in places) {
        final double x = place.dx.clamp(100, 400);

        expect((place - Offset(x, 100)).distance, lessThanOrEqualTo(50.01));
        for (final Offset other in places) {
          if (!identical(place, other)) {
            expect(
              (place - other).distance,
              greaterThan(25 * density.spacing - 0.01),
            );
          }
        }
      }

      /// No large gap in the middle.
      for (double x = 100; x <= 400; x += 5) {
        expect(
          places.map((Offset place) => (place - Offset(x, 100)).distance).min,
          lessThan(25 * density.spacing * 1.5),
        );
      }
      mpLocator.mpGeneralController.reset();
    }
  });

  test('a stroke is one undo step, and a second one only fills gaps', () {
    final TH2FileEditController controller = build();
    final int first = stroke(controller).length;
    final int second = stroke(controller).length;

    expect(second - first, lessThan(first / 4));
    if (second != first) {
      controller.undo();
    }
    expect(controller.th2File.getPoints(), hasLength(first));
    controller.undo();
    expect(controller.th2File.getPoints(), isEmpty);
    controller.redo();
    expect(controller.th2File.getPoints(), hasLength(first));
  });

  test('sizes and directions vary unless told not to', () {
    Set<String?> values(List<THPoint> points, THCommandOptionType type) =>
        <String?>{
          for (final THPoint point in points)
            point.getOption(type)?.specToFile().trim(),
        };

    final List<THPoint> varied = stroke(build());

    expect(
      values(varied, THCommandOptionType.orientation).length,
      greaterThan(20),
    );
    expect(values(varied, THCommandOptionType.plScale), <String?>{
      null,
      's',
      'l',
    });

    mpLocator.mpGeneralController.reset();
    expect(
      values(
        stroke(build(type: 'stalactite')),
        THCommandOptionType.orientation,
      ),
      <String?>{null},
    );

    mpLocator.mpGeneralController.reset();
    MPScatterBrush.isVaried = false;

    final List<THPoint> same = stroke(build());

    expect(values(same, THCommandOptionType.orientation), <String?>{null});
    expect(values(same, THCommandOptionType.plScale), <String?>{null});
  });

  test('the options of a saved symbol win over chance', () {
    final TH2FileEditController controller = build();

    MPSavedSymbols.use(
      controller,
      MPSavedSymbol(
        symbol: const MPPLATypeSubtype(
          pla: MPPLAType.point,
          type: 'pebbles',
          subtype: '',
        ),
        options: <THCommandOption>[
          THPLScaleCommandOption.sizeAsNamedWithParentMPID(
            parentMPID: 7,
            textScaleSize: 'xl',
          ),
        ],
      ),
    );
    for (final THPoint point in stroke(controller)) {
      expect(point.pointType.name, 'pebbles');
      expect(
        point.getOption(THCommandOptionType.plScale)!.specToFile().trim(),
        'xl',
      );
    }
  });

  test('stations and labels have no brush, and a long stroke ends', () {
    final TH2FileEditController controller = build();

    expect(controller.scatterBrush.isAvailable, isTrue);
    choose(controller, 'station');
    expect(controller.scatterBrush.isAvailable, isFalse);
    choose(controller, 'pebbles');
    MPScatterBrush.width = MPBrushWidth.wide;
    MPScatterBrush.density = MPBrushDensity.dense;

    final Stopwatch watch = Stopwatch()..start();

    controller.scatterBrush
      ..startStroke(Offset.zero)
      ..continueStroke(const Offset(20000, 0))
      ..finishStroke(const Offset(20000, 9000));
    printOnFailure('${watch.elapsedMilliseconds} ms');
    expect(
      controller.th2File.getPoints(),
      hasLength(MPScatterBrush.maxPointsPerStroke),
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  testWidgets('the tool scatters while dragged, and a cancel adds nothing', (
    WidgetTester tester,
  ) async {
    final TH2FileEditController controller = build();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: <Widget>[MPScatterBrushBar(controller: controller)],
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.shuffle), findsNothing);

    /// From a station, the brush turns to blocks.
    choose(controller, 'station');
    await tester.pump();
    await tester.tap(find.text('Brush'));
    await tester.pump();
    expect(controller.scatterBrush.isInUse, isTrue);
    expect(
      controller.elementEditController.getPointTypeAndSubtypeForNewPoint().type,
      'blocks',
    );
    choose(controller, 'station');
    await tester.pump();
    expect(controller.scatterBrush.isInUse, isFalse);
    expect(find.byIcon(Icons.shuffle), findsNothing);
    choose(controller, 'pebbles');
    controller.scatterBrush.isOn = false;
    await tester.pump();
    await tester.tap(find.text('Brush'));
    await tester.pump();
    expect(find.byIcon(Icons.shuffle), findsOneWidget);
    expect(controller.scatterBrush.isInUse, isTrue);

    controller.stateController
      ..onPrimaryButtonPointerDown(
        const PointerDownEvent(position: Offset(100, 100)),
      )
      ..onPrimaryButtonDragUpdate(
        const PointerMoveEvent(position: Offset(200, 100)),
      );
    expect(controller.scatterBrush.points, isNotEmpty);
    controller.stateController.onPrimaryButtonPointerCancel(
      const PointerCancelEvent(),
    );
    expect(controller.scatterBrush.points, isEmpty);
    expect(controller.th2File.getPoints(), isEmpty);

    controller.stateController
      ..onPrimaryButtonPointerDown(
        const PointerDownEvent(position: Offset(100, 100)),
      )
      ..onPrimaryButtonClick(const PointerUpEvent(position: Offset(100, 100)));
    expect(controller.th2File.getPoints(), isNotEmpty);

    /// Taller than a finger.
    expect(
      tester.getSize(find.byKey(const ValueKey('MPScatterBrush|wide'))),
      const Size.square(48),
    );
  });
}
