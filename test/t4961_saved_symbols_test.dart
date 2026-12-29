// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols_dialog.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final MPLocator mpLocator = MPLocator();
  const MPPLATypeSubtype blocks = MPPLATypeSubtype(
    pla: MPPLAType.point,
    type: 'blocks',
    subtype: '',
  );

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  tearDown(
    () => mpLocator.mpSettingsController.resetStringList(
      MPSettingID.Internal_SavedSymbols,
    ),
  );

  TH2FileEditController build() {
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditControllerForNewFile(
          scrapTHID: 'scrap-1',
          scrapOptions: const [],
          encoding: 'utf-8',
        );

    controller.setCanvasScale(1);

    return controller;
  }

  MPSavedSymbol large(MPPLATypeSubtype symbol) => MPSavedSymbol(
    symbol: symbol,
    options: <THCommandOption>[
      THPLScaleCommandOption.sizeAsNamedWithParentMPID(
        parentMPID: 7,
        textScaleSize: 'l',
      ),
      THOrientationCommandOption.fromStringWithParentMPID(
        parentMPID: 7,
        azimuth: '45',
      ),
      THIDCommandOption.forCWJM(
        parentMPID: 7,
        originalLineInTH2File: '',
        thID: 'mine',
      ),
    ],
  );

  /// The new point.
  THPoint addPoint(TH2FileEditController controller) {
    final Set<int> before = <int>{
      for (final THPoint point in controller.th2File.getPoints()) point.mpID,
    };
    final MPPLATypeSubtype symbol = controller.elementEditController
        .getPointTypeAndSubtypeForNewPoint();

    controller.elementEditController.addPoint(
      newPointScreenPosition: const Offset(10, 10),
      pointTypeString: symbol.type,
      pointSubtypeString: symbol.subtype,
    );

    return controller.th2File.getPoints().singleWhere(
      (THPoint point) => !before.contains(point.mpID),
    );
  }

  test('new elements get the options until another symbol is chosen', () {
    final TH2FileEditController controller = build();

    MPSavedSymbols.use(controller, large(blocks));

    for (int i = 0; i < 2; i++) {
      final THPoint point = addPoint(controller);

      expect(point.pointType.name, 'blocks');
      expect(
        point.getOption(THCommandOptionType.plScale)?.specToFile().trim(),
        'l',
      );
      expect(
        point.getOption(THCommandOptionType.orientation)?.specToFile(),
        '45',
      );
      expect(point.hasOption(THCommandOptionType.id), isFalse);
    }

    controller.elementEditController.activatePLATypeSubtypeForNewElement(
      blocks,
    );
    expect(
      addPoint(controller).hasOption(THCommandOptionType.plScale),
      isFalse,
    );

    MPSavedSymbols.use(controller, large(blocks));
    controller.stateController.setState(
      MPTH2FileEditStateType.selectEmptySelection,
    );
    controller.stateController.onButtonPressed(MPButtonType.addPoint);
    expect(
      addPoint(controller).hasOption(THCommandOptionType.plScale),
      isFalse,
    );
  });

  test(
    'saving a drawn element gives the same symbol, also after a restart',
    () {
      final TH2FileEditController controller = build();

      MPSavedSymbols.use(controller, large(blocks));

      final MPSavedSymbol saved = MPSavedSymbol.ofElement(
        addPoint(controller),
      )!;

      expect(saved, large(blocks));
      MPSavedSymbols.add(saved);
      expect(MPSavedSymbols.all, <MPSavedSymbol>[saved]);

      MPSavedSymbols.add(MPSavedSymbol(symbol: blocks, options: const []));
      MPSavedSymbols.add(saved);
      expect(MPSavedSymbols.all, hasLength(2));
      expect(MPSavedSymbols.all.first, saved);

      MPSavedSymbols.remove(saved);
      expect(MPSavedSymbols.all.single.options, isEmpty);
    },
  );

  test('what can not be read is left out', () {
    mpLocator.mpSettingsController.setStringList(
      MPSettingID.Internal_SavedSymbols,
      <String>[
        'nothing',
        '{"pla":"point","type":"ufo","subtype":"","options":[]}',
        large(blocks).key,
      ],
    );
    expect(MPSavedSymbols.all, <MPSavedSymbol>[large(blocks)]);
  });

  test('a freehand line gets the options of its saved symbol', () {
    final TH2FileEditController controller = build();

    MPSavedSymbols.use(
      controller,
      MPSavedSymbol(
        symbol: const MPPLATypeSubtype(
          pla: MPPLAType.line,
          type: 'wall',
          subtype: 'blocks',
        ),
        options: <THCommandOption>[
          THReverseCommandOption(
            parentMPID: 7,
            choice: THOptionChoicesOnOffType.on,
          ),
        ],
      ),
    );
    controller.stateController.onButtonPressed(MPButtonType.addFreehandLine);
    controller.freehandLineCreationController
      ..startStroke(Offset.zero)
      ..appendStrokeSample(const Offset(50, 0))
      ..finishStroke(const Offset(100, 50));

    final MPSavedSymbol drawn = MPSavedSymbol.ofElement(
      controller.th2File.getLines().single,
    )!;

    expect(drawn.symbol.subtype, 'blocks');
    expect(drawn.options.keys, contains(THCommandOptionType.reverse));
  });

  testWidgets('the list draws with a symbol and forgets it', (tester) async {
    final TH2FileEditController controller = build();

    MPSavedSymbols.add(large(blocks));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showMPSavedSymbols(context, controller),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('45'), findsOneWidget);

    await tester.tap(find.byType(MPSavedSymbolPicture));
    await tester.pumpAndSettle();
    expect(controller.activeAddElementButton, MPButtonType.addPoint);
    expect(controller.defaultOptionsController.savedSymbolInUse, large(blocks));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(MPSavedSymbols.all, isEmpty);
    expect(find.byType(MPSavedSymbolPicture), findsNothing);
  });
}
