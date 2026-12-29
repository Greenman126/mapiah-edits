// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_numeric_aux.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_option_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_window_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:mapiah/src/widgets/factories/mp_overlay_window_factory.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

/// Values that the option windows accepted, though the file that had them
/// couldn't be read again. t4275 found them.
void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();
  final AppLocalizationsEn en = AppLocalizationsEn();
  late TH2FileEditController controller;

  String text() => TH2FileWriter().serialize(controller.th2File);

  /// Opens a drawing with [elements] and the window of [type] for its first
  /// point, line or scrap.
  Future<void> open(
    WidgetTester tester,
    String elements,
    THCommandOptionType type, {
    THElementType elementType = THElementType.point,
  }) async {
    mpLocator.appLocalizations = en;
    MPTextToUser.initialize();
    mpLocator.mpGeneralController.reset();
    controller = mpLocator.mpGeneralController.getTH2FileEditController(
      filename: 'window.th2',
      fileBytes: Uint8List.fromList(
        utf8.encode('encoding utf-8\nscrap s\n${elements}endscrap\n'),
      ),
    );
    await tester.runAsync(() => controller.load());
    controller.updateScreenSize(const Size(1600, 1000));
    expect(controller.isBroken, isFalse);

    final THElement element = controller.th2File.elements.values.firstWhere(
      (THElement element) => element.elementType == elementType,
    );
    final TH2FileEditOptionEditController options =
        controller.optionEditController;

    if (element is THScrap) {
      controller.overlayWindowController.isOverlayWindowShown[MPWindowType
              .scrapOptions] =
          true;
      options
        ..setOptionsScrapMPID(element.mpID)
        ..updateElementOptionMapByMPID(element.mpID);
    } else {
      controller.selectionController.setSelectedElements(<THElement>[
        element,
      ], setState: true);
      if (type == THCommandOptionType.mark) {
        controller.stateController.setState(
          MPTH2FileEditStateType.editSingleLine,
        );
        controller.selectionController
          ..updateSelectableEndAndControlPoints()
          ..selectAllEndPoints();
        options
          ..setOptionElementsType(MPOptionElementType.lineSegment)
          ..updateElementOptionMapForLineSegments();
      } else {
        options.updateOptionStateMap();
      }
    }

    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Overlay(
            initialEntries: <OverlayEntry>[
              MPOverlayWindowFactory.createOptionChoices(
                th2FileEditController: controller,
                outerAnchorPosition: const Offset(300, 100),
                optionInfo: options.optionStateMap[type]!,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder okButton() => find.ancestor(
    of: find.text(en.mpButtonOK),
    matching: find.byWidgetPredicate(
      (Widget widget) => widget is ButtonStyleButton,
    ),
  );

  bool isOKEnabled(WidgetTester tester) =>
      tester.widget<ButtonStyleButton>(okButton()).enabled;

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(RadioListTile<String>, label));
    await tester.pump();
  }

  for (final (
        THCommandOptionType type,
        String elements,
        String choice,
        String right,
        List<String> wrong,
      )
      in <(THCommandOptionType, String, String, String, List<String>)>[
        (
          THCommandOptionType.altitudeValue,
          'point 1 2 altitude\n',
          en.mpChoiceSet,
          '12.5',
          <String>['', 'NaN', 'Infinity', '1e999', '.'],
        ),
        (
          THCommandOptionType.dimensionsValue,
          'point 1 2 dimensions\n',
          en.mpChoiceSet,
          '3',
          <String>['NaN', '-1', '1e999'],
        ),
        (
          THCommandOptionType.dateValue,
          'point 1 2 date\n',
          en.mpChoiceSet,
          '2020.12.31',
          <String>['2020.13.01', '2020.01.32', '20'],
        ),
        (
          THCommandOptionType.scrap,
          'point 1 2 section\n',
          en.mpScrapFreeText,
          's2@side.main',
          <String>['', '-s', 's@'],
        ),
        (
          THCommandOptionType.subtype,
          'point 1 2 u:thing\n',
          en.mpChoiceSet,
          'other-thing',
          <String>['a@b', 'a b', '"', '-a'],
        ),
        (
          THCommandOptionType.mark,
          'line wall\n0 0\n10 0\nendline\n',
          en.mpChoiceSet,
          'm1',
          <String>['12.5', '"', r'\', 'a b', '-a'],
        ),
        (
          THCommandOptionType.stations,
          '',
          en.mpChoiceSet,
          '1@side.main',
          <String>['', 'a b', '[', '1@'],
        ),
      ]) {
    testWidgets('the window of ${type.name} refuses $wrong', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        elements,
        type,
        elementType: switch (type) {
          THCommandOptionType.mark => THElementType.line,
          THCommandOptionType.stations => THElementType.scrap,
          _ => THElementType.point,
        },
      );
      await choose(tester, choice);

      final Finder field = find.byType(TextField).first;

      for (final String value in wrong) {
        await tester.enterText(field, right);
        await tester.pump();
        expect(isOKEnabled(tester), isTrue, reason: right);
        await tester.enterText(field, value);
        await tester.pump();
        expect(isOKEnabled(tester), isFalse, reason: value);
      }

      await tester.enterText(field, right);
      await tester.pump();
      await tester.tap(okButton());
      await tester.pump();
      expect(text(), contains(right));
    });
  }

  testWidgets('the walls of a scrap can be set', (WidgetTester tester) async {
    await open(
      tester,
      '',
      THCommandOptionType.walls,
      elementType: THElementType.scrap,
    );
    await choose(tester, en.thMultipleChoiceOnOffOff);
    expect(text(), contains('-walls off'));
  });

  testWidgets('the height of a passage can be unset', (
    WidgetTester tester,
  ) async {
    await open(
      tester,
      'point 1 2 passage-height -value [ +3 m ]\n',
      THCommandOptionType.passageHeightValue,
    );
    await choose(tester, en.mpChoiceUnset);
    await tester.tap(okButton());
    await tester.pump();
    expect(text(), isNot(contains('-value')));
  });

  testWidgets('a context names its type as Therion does, and can be unset', (
    WidgetTester tester,
  ) async {
    await open(tester, 'point 1 2 station\n', THCommandOptionType.context);
    await choose(tester, en.mpChoiceSet);
    await choose(tester, en.thElementPoint);
    await tester.tap(find.byType(DropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.thPointArcheoExcavation).last);
    await tester.pumpAndSettle();
    await tester.tap(okButton());
    await tester.pump();
    expect(text(), contains('-context point archeo-excavation'));
  });

  testWidgets('a border of an area keeps its id', (WidgetTester tester) async {
    await open(
      tester,
      'line border -id b\n0 0\n10 0\n10 10\n0 0\nendline\n'
      'area water\nb\nendarea\n',
      THCommandOptionType.id,
      elementType: THElementType.line,
    );
    await choose(tester, en.mpChoiceUnset);
    expect(find.text(en.mpIDNeededByAreaErrorMessage), findsOneWidget);
    expect(isOKEnabled(tester), isFalse);
  });

  test('a line has no altitude of its own, only its points do', () async {
    // Therion: "no line point specified".
    mpLocator.mpGeneralController.reset();
    controller = mpLocator.mpGeneralController.getTH2FileEditController(
      filename: 'wall.th2',
      fileBytes: Uint8List.fromList(
        utf8.encode('scrap s\nline wall\n0 0\n10 0\nendline\nendscrap\n'),
      ),
    );
    await controller.load();
    controller.selectionController.setSelectedElements(
      controller.th2File.getLines().toList(),
      setState: true,
    );
    controller.optionEditController.updateOptionStateMap();
    expect(
      controller.optionEditController.optionStateMap,
      isNot(contains(THCommandOptionType.altitude)),
    );
  });

  test('only numbers that a file can hold are read from a field', () {
    for (final String text in <String>['1', '-1.5', '+3', '.5', ' 2 ', '1e3']) {
      expect(MPNumericAux.tryParseNumber(text), double.parse(text));
    }
    for (final String text in <String>[
      '',
      '-',
      'NaN',
      'Infinity',
      '-Infinity',
      '1e999',
      '1 2',
      'a',
    ]) {
      expect(MPNumericAux.tryParseNumber(text), isNull, reason: text);
    }
  });
}
