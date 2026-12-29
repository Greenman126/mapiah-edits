// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/drawing_comparison/mp_comparison_page.dart';
import 'package:mapiah/src/drawing_comparison/mp_comparison_painter.dart';
import 'package:mapiah/src/drawing_comparison/mp_drawing_comparison.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';

import 'th_test_aux.dart';

const String _wall = 'line wall\n  0 0\n  100 0\n  100 100\n  0 100\nendline\n';
const String _pit = 'line pit -id drop\n  10 10\n  40 10\nendline\n';
const String _stalactite = 'point 50 50 stalactite\n';
const String _debris = 'point 90 20 debris\n';

String _drawing(List<String> elements) =>
    'encoding utf-8\nscrap a\n${elements.join('\n')}\nendscrap\n';

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator locator = MPLocator();

  setUp(() async {
    locator.appLocalizations = AppLocalizationsEn();
    await locator.mpSettingsController.initialized;
    MPTextToUser.initialize();
  });

  /// The differences as `kind type details`, sorted.
  Future<List<String>> compare(List<String> before, List<String> after) async {
    final List<MPDrawingCopy> copies = <MPDrawingCopy>[
      for (final List<String> elements in <List<String>>[before, after])
        (await MPDrawingCopy.read(
          filename: 'cave.th2',
          bytes: utf8.encode(_drawing(elements)),
        ))!,
    ];

    addTearDown(() {
      for (final MPDrawingCopy copy in copies) {
        copy.dispose();
      }
    });

    return <String>[
      for (final MPDrawingDifference difference in MPDrawingComparison.compare(
        copies.first,
        copies.last,
      ))
        <String>[
          difference.kind.name,
          difference.element.type.trim(),
          for (final MPChangeDetail detail in MPChangeDetail.values)
            if (difference.details.contains(detail)) detail.name,
        ].join(' '),
    ]..sort();
  }

  test('the same drawing has no differences, in any order', () async {
    expect(
      await compare(
        <String>[_wall, _pit, _stalactite],
        <String>[_stalactite, '# a comment\n', _wall, _pit],
      ),
      isEmpty,
    );
  });

  test('elements added and removed', () async {
    expect(
      await compare(
        <String>[_wall, _stalactite, _stalactite],
        <String>[_wall, _stalactite, _debris],
      ),
      <String>['added point debris', 'removed point stalactite'],
    );
  });

  test('elements that changed are paired', () async {
    expect(
      await compare(
        <String>[_wall, _pit, _stalactite],
        <String>[
          /// Shares three of its four line points.
          _wall.replaceFirst('100 100', '120 110'),

          /// The same ID far away, as another type.
          'line chimney -id drop\n  70 80\n  90 80\nendline\n',

          /// A bit to the side.
          'point 52 51 stalactite\n',
        ],
      ),
      <String>[
        'changed line chimney type shape',
        'changed line wall shape',
        'changed point stalactite shape',
      ],
    );
  });

  test('a curve bent without moving its line points', () async {
    const String straight = 'line wall\n  0 0\n  10 5 20 5 30 0\nendline\n';

    expect(
      await compare(
        <String>[straight],
        <String>[straight.replaceFirst('10 5 20 5', '10 9 20 9')],
      ),
      <String>['changed line wall shape'],
    );
  });

  test('an option changed', () async {
    expect(
      await compare(
        <String>[_wall],
        <String>[_wall.replaceFirst('wall', 'wall -reverse on')],
      ),
      <String>['changed line wall options'],
    );
  });

  testWidgets('the arrows go through the differences shown', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final MPComparisonPage page = MPComparisonPage(
      filename: 'cave.th2',
      before: utf8.encode(_drawing(<String>[_wall, _pit])),
      after: utf8.encode(_drawing(<String>[_wall, _stalactite, _debris])),
      beforeName: 'before.th2',
    );

    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: page));
      for (
        int i = 0;
        (i < 100) && find.byIcon(Icons.arrow_forward).evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });

    String focused() => tester
        .widget<Text>(find.byKey(const ValueKey<String>('MPComparisonFocused')))
        .data!;

    expect(find.text('before.th2'), findsOneWidget);
    expect(find.text('2 added'), findsOneWidget);
    expect(find.text('1 removed'), findsOneWidget);

    /// From the top of the drawing down.
    await tester.tap(find.byIcon(Icons.arrow_forward));
    await tester.pump();
    expect(focused(), startsWith('1 of 3: Stalactite'));
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(focused(), startsWith('3 of 3: Pit'));

    await tester.tap(
      find.byKey(const ValueKey<MPDifferenceKind>(MPDifferenceKind.removed)),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(focused(), startsWith('2 of 2: Debris'));

    await tester.tap(find.text('One over the other'));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<MPComparisonSide>(MPComparisonSide.both)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
