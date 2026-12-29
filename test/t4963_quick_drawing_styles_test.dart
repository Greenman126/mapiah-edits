// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_catalog.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_widgets.dart';
import 'package:mapiah/src/pages/th2_file_tabs_page.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:mapiah/src/widgets/th2_file_widget.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:material_ui/material_ui.dart';

import 'th2_element_tree_test_aux.dart';
import 'th_test_aux.dart';

const String _drawing =
    'encoding utf-8\n'
    'scrap first -scale [0 0 400 0 0 0 10 0 m]\n'
    'line wall\n  0 0\n  400 0\n  400 300\nendline\n'
    'point 100 100 stalactite\n'
    'endscrap\n'
    'scrap second -scale [0 0 400 0 0 0 10 0 m]\n'
    'line pit\n  0 400\n  400 400\nendline\n'
    'endscrap\n';

void main() {
  if (!THTestAux.ensureTestEnvironment()) {
    throw StateError('The test environment could not be initialized.');
  }

  final MPLocator locator = MPLocator();
  late TH2TreeTestProject project;

  setUp(() async {
    locator.appLocalizations = AppLocalizationsEn();
    await locator.mpSettingsController.initialized;
    MPTextToUser.initialize();
    locator.thProjectController.closeProject();
    locator.mpGeneralController.reset();
    locator.mpSettingsController.setBool(
      MPSettingID.Main_TelemetryConsent,
      false,
    );
    project = TH2TreeTestProject.create();
    project.write('a.th2', _drawing);
    addTearDown(project.delete);
    addTearDown(() {
      locator.mpSettingsController
        ..resetString(MPSettingID.Internal_FreehandLineFinish)
        ..resetStringList(MPSettingID.Internal_SavedSymbols)
        ..resetStringList(MPSettingID.Internal_ScatterBrush);
      MPInterfaceStyles.current = MPInterfaceStyle.classic;
      MPInterfaceStyles.userScale = 1;
      MPInterfaceStyles.isTouch = false;
      MPInterfaceStyles.isFingerDrawing = true;
      MPInterfaceStyles.isLeftHanded = false;
      MPStyleCommands.isFreehand = true;
    });
  });

  Future<TH2FileEditController> open(
    WidgetTester tester, {
    required MPInterfaceStyle style,
    Size size = const Size(1280, 800),
    double pixelRatio = 1,
    double textScale = 1,
    bool isTouch = false,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size * pixelRatio;
    tester.view.devicePixelRatio = pixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    MPInterfaceStyles.current = style;
    MPInterfaceStyles.isTouch = isTouch;

    final String path = project.pathOf('a.th2');

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: TH2FileTabsPage(th2FilePaths: <String>[path]),
      ),
    );
    await tester.pump();
    await settleTH2Load(tester, path);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    return locator.mpGeneralController.getTH2FileEditControllerIfExists(path)!;
  }

  Finder buttonOf(String id) => find.byWidgetPredicate(
    (Widget widget) => (widget is MPStyleButton) && (widget.command.id == id),
  );

  Future<void> drag(
    WidgetTester tester,
    List<Offset> points, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    final TestGesture finger = await tester.startGesture(
      points.first,
      kind: kind,
    );

    await tester.pump(const Duration(milliseconds: 120));
    for (final Offset point in points.skip(1)) {
      await finger.moveTo(point);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.up();
    await tester.pump(const Duration(milliseconds: 100));
  }

  for (final MPInterfaceStyle style in const <MPInterfaceStyle>[
    MPInterfaceStyle.workbench,
    MPInterfaceStyle.sketchbook,
  ]) {
    for (final (Size, double) screen in const <(Size, double)>[
      (Size(320, 568), 2),
      (Size(390, 844), 3),
      (Size(844, 390), 3),
      (Size(1366, 768), 1),
    ]) {
      final Size size = screen.$1;
      final String where =
          '${style.name}, ${size.width.round()}x${size.height.round()}';

      testWidgets('$where: a finger draws a smooth line', (tester) async {
        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: size,
          pixelRatio: screen.$2,
          isTouch: true,
        );
        final Offset middle = tester.getCenter(find.byType(TH2FileWidget));
        final int before = controller.th2File.getLines().length;

        await tester.tap(buttonOf('draw'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Smooth').hitTestable());
        await tester.pump();
        expect(MPLineFinish.current, MPLineFinish.smooth);

        await drag(tester, <Offset>[
          for (int i = 0; i <= 40; i++)
            middle +
                Offset.fromDirection(
                  -math.pi * i / 40,
                  60 + (2 * math.sin(i * 1.7)),
                ),
        ]);

        final List<THLine> lines = controller.th2File.getLines().toList();

        expect(lines, hasLength(before + 1));
        expect(
          lines
              .firstWhere(
                (THLine line) => line
                    .getLineSegments(controller.th2File)
                    .any((THLineSegment s) => s is THBezierCurveLineSegment),
              )
              .getLineSegments(controller.th2File)
              .length,
          lessThan(8),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('$where: a finger scatters, two zoom', (tester) async {
        final TH2FileEditController controller = await open(
          tester,
          style: style,
          size: size,
          pixelRatio: screen.$2,
          isTouch: true,
        );
        final Offset middle = tester.getCenter(find.byType(TH2FileWidget));

        MPSymbolCatalog.use(
          controller,
          const MPPLATypeSubtype(
            pla: MPPLAType.point,
            type: 'pebbles',
            subtype: '',
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Brush').hitTestable());
        await tester.pump(const Duration(milliseconds: 300));
        for (final String choice in <String>['wide', 'dense', 'varied']) {
          final Finder button = find.byKey(ValueKey('MPScatterBrush|$choice'));

          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getSize(button), const Size.square(48));
        }

        final int before = controller.th2File.getPoints().length;

        /// Up from the middle, where the bar isn't.
        await drag(tester, <Offset>[
          for (int i = 0; i <= 10; i++) middle + Offset(-50 + (i * 10), -40),
        ]);

        final int after = controller.th2File.getPoints().length;

        expect(after, greaterThan(before + 3));

        final double scale = controller.canvasScale;
        final TestGesture first = await tester.startGesture(
          middle + const Offset(-20, -40),
        );

        /// Late enough for the brush to have started.
        await tester.pump(const Duration(milliseconds: 120));
        expect(controller.scatterBrush.isPainting, isTrue);

        final TestGesture second = await tester.startGesture(
          middle + const Offset(20, -40),
          pointer: 9,
        );

        await second.moveBy(const Offset(40, 0));
        await tester.pump();
        await first.up();
        await second.up();
        await tester.pump(const Duration(milliseconds: 100));
        expect(controller.canvasScale, greaterThan(scale));
        expect(controller.th2File.getPoints(), hasLength(after));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('${style.name}: a symbol is saved, drawn again and forgotten', (
      tester,
    ) async {
      final TH2FileEditController controller = await open(
        tester,
        style: style,
        size: const Size(390, 844),
        pixelRatio: 3,
        isTouch: true,
      );
      final THPoint point = controller.th2File.getPoints().single;

      controller.execute(
        MPSetOptionToElementCommand(
          toOption: THPLScaleCommandOption.sizeAsNamedWithParentMPID(
            parentMPID: point.mpID,
            textScaleSize: 'xl',
          ),
        ),
      );
      controller.selectionController.setSelectedElements(<THElement>[
        controller.th2File.elementByMPID(point.mpID),
      ]);
      controller.stateController.setState(
        MPTH2FileEditStateType.selectNonEmptySelection,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(buttonOf('saveSymbol'));
      await tester.tap(buttonOf('saveSymbol'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(MPSavedSymbols.all, hasLength(1));
      expect(find.text('Symbol saved: Stalactite'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));

      MPStyleCommands(controller).deselect.onTap!();
      await tester.pump(const Duration(milliseconds: 300));

      final Finder tile = find.byWidgetPredicate(
        (Widget widget) => (widget is MPSymbolTile) && (widget.saved != null),
      );

      expect(tile.hitTestable(), findsOneWidget);
      await tester.tap(tile);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(tester.getCenter(find.byType(TH2FileWidget)));
      await tester.pump(const Duration(milliseconds: 300));

      final List<THPoint> points = controller.th2File.getPoints().toList();

      expect(points, hasLength(2));
      for (final THPoint point in points) {
        expect(
          point.getOption(THCommandOptionType.plScale)!.specToFile().trim(),
          'xl',
        );
      }

      await tester.tap(buttonOf('allSymbols'));
      await tester.pumpAndSettle();
      await tester.tap(buttonOf('chooseFavorites'));
      await tester.pumpAndSettle();
      await tester.tap(tile.last);
      await tester.pumpAndSettle();
      expect(MPSavedSymbols.all, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the search finds the brush, and it turns to blocks', (
    tester,
  ) async {
    final TH2FileEditController controller = await open(
      tester,
      style: MPInterfaceStyle.sketchbook,
    );

    MPSymbolCatalog.use(
      controller,
      const MPPLATypeSubtype(
        pla: MPPLAType.point,
        type: 'station',
        subtype: '',
      ),
    );

    final MPStyleCommand brush = MPStyleCommands(controller).all
        .singleWhere((MPStyleCommand command) => command.id == 'brush');

    brush.onTap!();
    expect(controller.scatterBrush.isInUse, isTrue);
    expect(
      controller.elementEditController.getPointTypeAndSubtypeForNewPoint().type,
      'blocks',
    );
    MPStyleCommands(controller).brush.onTap!();
    expect(controller.scatterBrush.isInUse, isFalse);
    await tester.pump(const Duration(milliseconds: 300));
  });
}
