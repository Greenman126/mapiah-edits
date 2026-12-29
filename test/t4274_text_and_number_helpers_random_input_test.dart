// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_next_after_web.dart';
import 'package:mapiah/src/auxiliary/mp_numeric_aux.dart';
import 'package:mapiah/src/auxiliary/th2_text_editor_lexer.dart';
import 'package:mapiah/src/auxiliary/th_project_text_edit_aux.dart';
import 'package:mapiah/src/auxiliary/th_text_completion_aux.dart';
import 'package:mapiah/src/auxiliary/th_text_editor_fold_aux.dart';
import 'package:mapiah/src/auxiliary/th_text_editor_syntax_highlighter.dart';
import 'package:mapiah/src/auxiliary/th_text_line_diff_aux.dart';
import 'package:mapiah/src/auxiliary/th_text_search_aux.dart';
import 'package:mapiah/src/auxiliary/th_text_toggle_comment_aux.dart';
import 'package:mapiah/src/elements/th_station_index/th_line_edit.dart';

import 'th_test_aux.dart';

final int _rounds = int.parse(Platform.environment['FUZZ_ROUNDS'] ?? '1');
final int _seed = int.parse(Platform.environment['FUZZ_SEED'] ?? '1');

const List<String> _words = <String>[
  '', ' ', '\t', '#', '# x', '"', '""', '"a b"', '[', ']', '[1 2 m]', r'\', //
  '-', '--', '-id', '-ID', '-scale', '-projection plan', '-1.5', '1e5', '.', //
  '1@a.b', '@', 'scrap', 'endscrap', 'line', 'LINE', 'wall', 'wall:', //
  'endline', 'area', 'endarea', 'point', 'station', 'survey', 'endsurvey', //
  'centreline', 'centerline', 'endcentreline', 'data normal', 'map', 'join', //
  'endmap', 'comment', 'endcomment', 'layout', 'code tex-map', 'endcode', //
  'endlayout', 'export', 'select', 'source', 'input', 'smooth', 'off', //
  '##XTHERION## a',
  '##MAPIAH##',
  'ação',
  '日本',
  '😀',
  '\r',
  'xxxxxxxxxxxxxxxxxxxx', //
];

/// Text of up to thirty lines of up to six of [_words].
String _randomText(math.Random random) => <String>[
  for (int line = random.nextInt(30); line >= 0; line--)
    <String>[
      for (int word = random.nextInt(6); word > 0; word--)
        _words[random.nextInt(_words.length)],
    ].join(' '),
].join('\n');

bool _isSubsequence(List<String> part, List<String> whole) {
  int found = 0;

  for (final String line in whole) {
    if ((found < part.length) && (part[found] == line)) {
      found++;
    }
  }

  return found == part.length;
}

/// The double next to [value] with the same sign, going away from zero, as
/// the bits of doubles are ordered.
double _nextByBits(double value) {
  final ByteData data = ByteData(8)..setFloat64(0, value);

  data.setUint64(0, data.getUint64(0) + 1);

  return data.getFloat64(0);
}

void main() {
  THTestAux.ensureTestEnvironment();

  test('the tokens of any text are in it, in order and not empty', () {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 3000 * _rounds; i++) {
      final String text = _randomText(random);

      for (final THTextEditorLanguage language in THTextEditorLanguage.values) {
        int end = 0;

        for (final THTextEditorToken token in tokenizeTherionText(
          text,
          language: language,
        )) {
          expect(token.start, greaterThanOrEqualTo(end), reason: text);
          expect(token.end, greaterThan(token.start), reason: text);
          end = token.end;
        }
        expect(end, lessThanOrEqualTo(text.length), reason: text);
      }
    }
  });

  test('what can be folded in any text has at least two of its lines', () {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 3000 * _rounds; i++) {
      final String text = _randomText(random);
      final int lineCount = text.split('\n').length;

      for (final THTextEditorLanguage language in THTextEditorLanguage.values) {
        int start = 0;

        for (final THTextEditorFoldRegion region in buildFoldRegions(
          text,
          language: language,
        )) {
          expect(region.startLine, greaterThanOrEqualTo(start), reason: text);
          expect(region.endLine, greaterThan(region.startLine), reason: text);
          expect(region.endLine, lessThan(lineCount), reason: text);
          start = region.startLine;
        }
      }
      expect(scanTH2EditorText(text).foldRegions, isNotNull);
    }
  });

  test('a suggestion anywhere replaces the word before the caret', () {
    final math.Random random = math.Random(_seed);
    int suggestions = 0;

    for (int i = 0; i < 3000 * _rounds; i++) {
      final String text = _randomText(random);
      final int caret = random.nextInt(text.length + 1);
      final TextEditingValue value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: caret),
      );

      for (final THTextCompletionDialect dialect
          in THTextCompletionDialect.values) {
        final THTextCompletionResult? result = THTextCompletionAux.complete(
          value: value,
          dialect: dialect,
          isExplicit: random.nextBool(),
        );

        if (result == null) {
          continue;
        }

        expect(result.items, isNotEmpty);
        expect(result.replaceRange.end, caret);
        suggestions++;

        final THTextCompletionItem item =
            result.items[random.nextInt(result.items.length)];
        final bool addsBlockEnd = random.nextBool();
        final TextEditingValue applied = THTextCompletionAux.apply(
          value,
          result,
          item,
          addsBlockEnd: addsBlockEnd,
        );
        final String before = text.substring(0, result.replaceRange.start);

        expect(applied.text, startsWith('$before${item.insertText}'));
        if (!addsBlockEnd || (item.blockEnd == null)) {
          expect(applied.text, endsWith(text.substring(caret)));
        }
        expect(applied.selection.isCollapsed, isTrue);
        expect(
          applied.selection.baseOffset,
          inInclusiveRange(before.length, applied.text.length),
        );
      }
    }

    expect(suggestions, greaterThan(500));
  });

  test('toggling comments twice gives the same text and selection', () {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 3000 * _rounds; i++) {
      final String text = _randomText(random);
      final TextEditingValue value = TextEditingValue(
        text: text,
        selection: TextSelection(
          baseOffset: random.nextInt(text.length + 1),
          extentOffset: random.nextInt(text.length + 1),
        ),
      );
      final TextEditingValue once = THTextToggleCommentAux.toggle(value);

      if (once.text.length <= text.length) {
        // Uncommented, or nothing to comment.
        continue;
      }

      final TextEditingValue twice = THTextToggleCommentAux.toggle(once);

      expect(twice.text, text);
      expect(twice.selection, value.selection, reason: '$value');
    }
  });

  test('the lines that a diff leaves out are in both texts', () {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 3000 * _rounds; i++) {
      final List<String> saved = _randomText(random).split('\n');
      final List<String> current = List<String>.of(saved);

      for (int change = random.nextInt(6); change > 0; change--) {
        final int index = random.nextInt(current.length);

        switch (random.nextInt(3)) {
          case 0:
            current.insert(index, _words[random.nextInt(_words.length)]);
          case 1:
            current[index] = _words[random.nextInt(_words.length)];
          case 2:
            if (current.length > 1) {
              current.removeAt(index);
            }
        }
      }

      final THTextLineDiff diff = thTextLineDiff(
        saved: saved.join('\n'),
        current: current.join('\n'),
      );
      final List<String> unchanged = <String>[
        for (int line = 0; line < current.length; line++)
          if (!<THTextLineRange>[...diff.addedLines, ...diff.modifiedLines].any(
            (THTextLineRange range) =>
                (line >= range.start) && (line < range.end),
          ))
            current[line],
      ];

      expect(_isSubsequence(unchanged, saved), isTrue, reason: '$diff');
      expect(diff.isEmpty, saved.join('\n') == current.join('\n'));
      if (diff.removalLines.isEmpty && diff.modifiedLines.isEmpty) {
        expect(unchanged, saved);
      }
    }
  });

  test('the matches of a search are what is searched, in order', () {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 3000 * _rounds; i++) {
      final String text = _randomText(random);
      final String query = _words[random.nextInt(_words.length)];
      int end = 0;

      for (final TextRange match in findPlainTextMatches(
        content: text,
        query: query,
        caseSensitive: true,
      )) {
        expect(match.start, greaterThanOrEqualTo(end));
        expect(match.textInside(text), query);
        end = match.end;
      }
      expect(end > 0, query.isNotEmpty && text.contains(query));
    }
  });

  test('edits of lines keep the line ending of the file', () {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 2000 * _rounds; i++) {
      final int lineCount = random.nextInt(5) + 2;
      final String content =
          '${List<String>.filled(lineCount, 'x').join('\r\n')}'
          '${random.nextBool() ? '\r\n' : ''}';
      final List<THLineEdit> edits = <THLineEdit>[
        for (int edit = random.nextInt(4); edit >= 0; edit--)
          switch (random.nextInt(3)) {
            0 => THLineEdit.insert(random.nextInt(lineCount + 3), 'new'),
            1 => THLineEdit.replace(random.nextInt(lineCount + 3), 'new'),
            _ => THLineEdit.remove(random.nextInt(lineCount + 3)),
          },
      ];
      final String edited = THProjectTextEditAux.applyLineEdits(content, edits);
      final String inserted = THProjectTextEditAux.insertLine(
        content: content,
        line: 'new',
        beforeLine: random.nextInt(lineCount + 3),
      );

      for (final String text in <String>[edited, inserted]) {
        expect(
          '\n'.allMatches(text).length,
          '\r\n'.allMatches(text).length,
          reason: '${<String>[content, text]} $edits',
        );
        expect(text.replaceAll('\r\n', ''), isNot(contains('\r')));
      }
    }
  });

  test('the next double up and down is the next one, on every platform', () {
    final math.Random random = math.Random(_seed);
    final ByteData data = ByteData(8);

    for (int i = 0; i < 20000 * _rounds; i++) {
      data
        ..setUint32(0, random.nextInt(1 << 32))
        ..setUint32(4, random.nextInt(1 << 32));

      final double value = data.getFloat64(0).abs();

      if (!value.isFinite || (value == 0)) {
        continue;
      }

      final double next = _nextByBits(value);

      expect(MPNumericAux.nextUpReal(value), next);
      expect(MPNumericAux.nextDownReal(-value), -next);
      expect(MPNumericAux.nextDownReal(next), value, reason: '$value');
      expect(MPNextAfterWeb.nextUp(value), next, reason: '$value');
      expect(MPNextAfterWeb.nextDown(next), value, reason: '$value');
      expect(MPNextAfterWeb.nextDown(-value), -next, reason: '$value');
    }
  });

  test('zooming in and out always changes the zoom the right way', () {
    for (double exponent = -12; exponent < 12; exponent += 0.013) {
      final double scale = math.pow(10, exponent).toDouble();

      for (final double factor in <double>[1.05, 1.1, 1.25, 1.5, 2]) {
        final double larger = MPNumericAux.calculateNextZoomLevel(
          scale: scale,
          factor: factor,
          isIncrease: true,
        );
        final double smaller = MPNumericAux.calculateNextZoomLevel(
          scale: scale,
          factor: factor,
          isIncrease: false,
        );

        expect(larger, greaterThan(scale), reason: '$scale $factor');
        expect(smaller, lessThan(scale), reason: '$scale $factor');
        expect(smaller, greaterThan(0), reason: '$scale $factor');
      }

      final double? shown = MPNumericAux.parseScalePercentage(
        MPNumericAux.roundScaleAsTextPercentage(scale),
      );

      expect(shown, isNotNull);
      expect(shown! / scale, closeTo(1, 0.006), reason: '$scale');
    }
  });
}
