// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_option_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_window_type.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/mp_th2_file_edit_state.dart';
import 'package:mapiah/src/widgets/factories/mp_overlay_window_factory.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

const String _drawing = '''encoding UTF-8
scrap s1 -projection plan -scale [0 0 100 0 0 0 10 0 m] -author 2020 "A b" -title "x ""y"""
  point 0 0 station -name 1@a -id p1
  point 0 0 station
  point 0 0 label -text "a b" -orientation 45 -scale xl
  point 0 0 label
  point 0 0 altitude -value [ fix 1300 m ]
  point 0 0 altitude
  point 0 0 date -value 2020.03.04
  point 0 0 date
  point 0 0 dimensions -value [ 1 2 m ]
  point 0 0 dimensions
  point 0 0 passage-height -value [ +3 -2 ft ]
  point 0 0 passage-height
  point 0 0 height -value [ +3? m ]
  point 0 0 height
  point 0 0 extra -dist [ 10 m ] -from 1@a
  point 0 0 extra
  point 0 0 continuation -explored [ 20 ft ] -text more
  point 0 0 continuation
  point 0 0 section -scrap s2
  point 0 0 section
  point 0 0 u:thing -scale 2.5 -attr a 1 -attr b "2 3"
  line wall:blocks -id l1 -close on -reverse on -outline in
    0 0
    100 0
    100 100
    0 0
  endline
  line slope -border off
    0 0
      orientation 90
      l-size 20
    10 10
  endline
  line arrow -head both
    0 0
    10 10
  endline
  line contour -gradient center
    0 0
    10 10
  endline
  line label -text "x y" -scale s
    0 0
    10 10
  endline
  line pit -height 12
    0 0
    10 10
  endline
  line wall
    0 0
      altitude .
    10 10
  endline
  area water -id a1
    l1
  endarea
endscrap
scrap s2 -scale 200
endscrap
''';

const List<String> _texts = <String>[
  '', ' ', '0', '1', '-1', '12.5', '-0.5', '+3', '1,5', '1e5', '1e400', //
  '1e-400', 'NaN', 'Infinity', '-Infinity', '0x10', '360', '-1e25', //
  '1 2', '.5', '5.', '.', '-', '--', 'a', 'a b', 'a@b.c', '"', 'a"b', //
  '""', '[', ']', '[1', '#', '# x', r'\', r'a\', 'ação', '日本', '😀', //
  'p1', 's1', 'l1', '2020', '2020.13.45', '2020.02.30', '2020.01.01', //
  '2021.01.01 - 2020.01.01', '2020.01.01@25:61:61', 'UTM33', 'EPSG:x', //
  'a\nb', '  a  ', '-id', '1@a 2@b', '1@a,2@a', '::', '@', 'station', //
];

final int _rounds = int.parse(Platform.environment['FUZZ_ROUNDS'] ?? '1');
final int _seed = int.parse(Platform.environment['FUZZ_SEED'] ?? '1');
const int _tries = 6;
const int _actions = 5;
const int _stackLines = 8;

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();

  Future<TH2FileEditController> open() async {
    mpLocator.appLocalizations = AppLocalizationsEn();
    MPTextToUser.initialize();
    mpLocator.mpGeneralController.reset();

    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(
          filename: 'options.th2',
          fileBytes: Uint8List.fromList(utf8.encode(_drawing)),
        );

    await controller.load();
    controller.updateScreenSize(const Size(1600, 1000));
    expect(controller.isBroken, isFalse);

    return controller;
  }

  /// Selects one to three elements of the kind that [target] is, or the end
  /// points of a line, or the scrap, and gives the options they may have.
  Map<THCommandOptionType, MPOptionInfo> select(
    TH2FileEditController controller,
    int target,
    math.Random random,
  ) {
    final TH2File file = controller.th2File;
    final List<THElement> elements = <THElement>[
      ...file.getPoints(),
      ...file.getLines(),
      ...file.getAreas(),
    ];
    final TH2FileEditOptionEditController options =
        controller.optionEditController;

    if (target == elements.length) {
      controller.overlayWindowController.isOverlayWindowShown[MPWindowType
              .scrapOptions] =
          true;
      options
        ..setOptionsScrapMPID(file.getScraps().first.mpID)
        ..setOptionElementsType(MPOptionElementType.pla)
        ..updateElementOptionMapByMPID(file.getScraps().first.mpID);

      return options.optionStateMap;
    }

    final THElement first = elements[target];
    final List<THElement> selected = <THElement>[
      first,
      for (final THElement other in elements)
        if ((other != first) &&
            (other.elementType == first.elementType) &&
            (random.nextInt(elements.length) == 0))
          other,
    ];

    controller.selectionController.setSelectedElements(
      selected,
      setState: true,
    );
    if ((first is THLine) && (selected.length == 1) && random.nextBool()) {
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
      options
        ..setOptionElementsType(MPOptionElementType.pla)
        ..updateOptionStateMap();
    }

    return options.optionStateMap;
  }

  /// Does something in the window that is open, and says what.
  Future<String> act(WidgetTester tester, math.Random random) async {
    final List<Finder> kinds = <Finder>[
      find.byType(TextField),
      find.byWidgetPredicate((Widget widget) => widget is RadioListTile),
      find.byWidgetPredicate((Widget widget) => widget is Radio),
      find.byType(Switch),
      find.byType(Checkbox),
      find.byType(IconButton),
    ].where((Finder finder) => finder.evaluate().isNotEmpty).toList();

    if (kinds.isEmpty) {
      return 'nothing to do';
    }

    final Finder kind = kinds[random.nextInt(kinds.length)];
    final Finder one = kind.at(random.nextInt(kind.evaluate().length));

    if (one.evaluate().single.widget is TextField) {
      final String text = _texts[random.nextInt(_texts.length)];

      await tester.enterText(one, text);
      await tester.pump();

      return 'type "$text"';
    }

    final String label = '${one.evaluate().single.widget.key}';

    await tester.tap(one, warnIfMissed: false);
    await tester.pump();

    return 'tap $label';
  }

  final Set<String> failures = <String>{};
  final Set<THCommandOptionType> changedTypes = <THCommandOptionType>{};

  /// Fills in the window of [optionType] and confirms it.
  Future<void> tryOption(
    WidgetTester tester,
    int target,
    THCommandOptionType? optionType,
    math.Random random,
    void Function(Iterable<THCommandOptionType>) onOptions,
  ) async {
    final TH2FileEditController controller = (await tester.runAsync(open))!;
    final Map<THCommandOptionType, MPOptionInfo> options = select(
      controller,
      target,
      random,
    );

    onOptions(options.keys);
    if (optionType == null) {
      return;
    }

    String text() => TH2FileWriter().serialize(controller.th2File);

    final MPOptionInfo info = options[optionType]!;
    final List<String> done = <String>['$target $optionType ${info.state}'];
    final String before = text();

    void fail(String reason) => failures.add('${done.join(', ')}:\n$reason');

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Overlay(
            initialEntries: <OverlayEntry>[
              MPOverlayWindowFactory.createOptionChoices(
                th2FileEditController: controller,
                outerAnchorPosition: const Offset(300, 100),
                optionInfo: info,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final Finder ok = find.ancestor(
      of: find.text(AppLocalizationsEn().mpButtonOK),
      matching: find.byWidgetPredicate(
        (Widget widget) => widget is ButtonStyleButton,
      ),
    );

    Object? exception;

    for (int action = 0; action < _actions; action++) {
      done.add(await act(tester, random));
      exception = tester.takeException();
      if ((exception != null) || (text() != before)) {
        break;
      }
    }

    if ((exception == null) && ok.evaluate().isNotEmpty && (text() == before)) {
      if (tester.widget<ButtonStyleButton>(ok.first).enabled) {
        done.add('OK');
        await tester.tap(ok.first, warnIfMissed: false);
        await tester.pump();
      }
    }

    exception ??= tester.takeException();
    if (exception != null) {
      final List<String> stack = exception is Error
          ? '${exception.stackTrace}'.split('\n')
          : <String>[];

      fail('$exception\n${stack.take(_stackLines).join('\n')}');
      await tester.pumpWidget(const SizedBox());

      return;
    }

    final String after = text();

    if (after == before) {
      return;
    }

    changedTypes.add(optionType);

    final (TH2File read, bool isSuccessful, List<String> errors) = (await tester
        .runAsync(
          () => TH2FileParser().parse(
            'saved.th2',
            fileBytes: Uint8List.fromList(utf8.encode(after)),
          ),
        ))!;
    final String changed = after
        .split('\n')
        .where((String line) => !before.contains(line))
        .join('\n');

    if (!isSuccessful) {
      fail('Saved file is broken: $changed\n$errors');
    } else if ((optionType != THCommandOptionType.linePointGradient) &&
        // Read as an option of the line, as in Therion, unless it is `point`.
        (TH2FileWriter().serialize(read) != after)) {
      fail('Read back differently: $changed');
    }

    controller.undo();
    if (text() != before) {
      fail('Not undone: $changed');
    }
    controller.redo();
    if (text() != after) {
      fail('Not done again: $changed');
    }
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('any value typed in an option window is refused, or can be '
      'written, read again and undone', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final math.Random random = math.Random(_seed);

    await tester.runAsync(() => mpLocator.mpSettingsController.initialized);

    for (int i = 0; i < _tries * _rounds; i++) {
      // The targets are the points, lines and areas, and then the scrap.
      for (int target = 0; target <= 29; target++) {
        List<THCommandOptionType> types = <THCommandOptionType>[];
        final int targetSeed = random.nextInt(1 << 30);

        await tryOption(
          tester,
          target,
          null,
          math.Random(targetSeed),
          (Iterable<THCommandOptionType> all) => types = all.toList(),
        );
        if (types.isEmpty) {
          continue;
        }
        await tryOption(
          tester,
          target,
          types[random.nextInt(types.length)],
          math.Random(targetSeed),
          (Iterable<THCommandOptionType> _) {},
        );
      }
    }

    expect(failures, isEmpty, reason: failures.join('\n\n'));
    // Most windows need more tries than these to reach a value they accept.
    expect(changedTypes.length, greaterThan(_rounds > 1 ? 30 : 5));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
