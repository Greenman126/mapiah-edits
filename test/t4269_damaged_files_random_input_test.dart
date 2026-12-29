// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/exceptions/th_custom_exception.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/mp_file_read_write/th_config_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th_config_file_writer.dart';
import 'package:mapiah/src/mp_file_read_write/th_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th_file_writer.dart';
import 'package:mapiah/src/mp_file_read_write/xvi_file_parser.dart';

import 'th_test_aux.dart';

/// Words that a damaged or odd file may have in any place.
const List<String> _oddWords = <String>[
  '',
  '-',
  '--',
  '1e999',
  '-1e999',
  '1e-400',
  'nan',
  'NaN',
  'inf',
  '9999999999999999999999999',
  '0x10',
  '1,5',
  '+-3',
  '"',
  '""',
  '"unclosed',
  '[',
  ']',
  '[ 0 0 1',
  r'\',
  '#',
  '{',
  '}',
  '\u0000',
  '\t',
  '\u00e7\u00e3o',
  '\u{1F987}',
  '\ufeff',
  '\u202e',
  '-clip',
  '-id',
  '-close',
  'endline',
  'endscrap',
  'endcomment',
  'comment',
  'scrap',
  'line',
  'encoding',
  '##XTHERION##',
  'smooth',
  'l-size',
  '-text ""',
];

/// XTherion has no way to write a file name that has a quote.
final RegExp _hasQuoteInImageName = RegExp('xth_me_image_insert .*""');

/// How many damaged versions of each kind of file are read. More of them can
/// be tried by hand: `FUZZ_ROUNDS=20 flutter test ...`.
final int _rounds = int.parse(Platform.environment['FUZZ_ROUNDS'] ?? '1');
final int _seed = int.parse(Platform.environment['FUZZ_SEED'] ?? '1');

/// [text] after one to four random changes.
String _damage(String text, math.Random random) {
  final List<String> lines = text.split('\n');

  for (int change = random.nextInt(4); change >= 0; change--) {
    if (lines.isEmpty) {
      break;
    }

    final int index = random.nextInt(lines.length);
    final List<String> words = lines[index].split(' ');
    final int word = random.nextInt(words.length);
    final String oddWord = _oddWords[random.nextInt(_oddWords.length)];

    switch (random.nextInt(9)) {
      case 0:
        lines.removeAt(index);
      case 1:
        lines.insert(random.nextInt(lines.length), lines[index]);
      case 2:
        words[word] = oddWord;
        lines[index] = words.join(' ');
      case 3:
        words.insert(word, oddWord);
        lines[index] = words.join(' ');
      case 4:
        words.removeAt(word);
        lines[index] = words.join(' ');
      case 5:
        lines.removeRange(index, lines.length);
      case 6:
        lines[index] = lines[index].substring(
          0,
          random.nextInt(lines[index].length + 1),
        );
      case 7:
        lines[index] = '${lines[index]}${r'\'}';
      case 8:
        lines.insert(index, oddWord);
    }
  }

  return lines.join('\n');
}

List<File> _files(bool Function(String path) isWanted) =>
    Directory('test/auxiliary')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File file) => isWanted(file.path))
        .where((File file) => file.lengthSync() < 20000)
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));

/// The text of [file], or null when it isn't UTF-8.
String? _textOf(File file) {
  try {
    return utf8.decode(file.readAsBytesSync());
  } on FormatException {
    return null;
  }
}

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator mpLocator = MPLocator();

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  Future<(TH2File, bool)> parseTH2(String text) async {
    final (
      TH2File file,
      bool isSuccessful,
      List<String> _,
    ) = await TH2FileParser().parse(
      'damaged.th2',
      fileBytes: Uint8List.fromList(utf8.encode(text)),
    );

    return (file, isSuccessful);
  }

  test('a damaged .th2 file never stops the parser, and what it reads as '
      'right is written and read again the same', () async {
    final math.Random random = math.Random(_seed);
    final List<String> failures = <String>[];
    final List<String> texts = _files((String path) => path.endsWith('.th2'))
        .map(_textOf)
        .nonNulls
        .toList();

    expect(texts.length, greaterThan(100));

    for (int i = 0; i < texts.length * 4 * _rounds; i++) {
      final String text = _damage(texts[i % texts.length], random);

      try {
        final (TH2File file, bool isSuccessful) = await parseTH2(text);

        if (!isSuccessful) {
          continue;
        }

        final String written = TH2FileWriter().serialize(file);
        final (TH2File again, bool isAgainSuccessful) = await parseTH2(written);
        final String writtenAgain = TH2FileWriter().serialize(again);

        if (!isAgainSuccessful) {
          failures.add('NOT READ AGAIN\n$text\n--- written\n$written');
        } else if ((written != writtenAgain) &&
            !_hasQuoteInImageName.hasMatch(written)) {
          failures.add(
            'CHANGED\n$text\n--- written\n$written\n--- again\n$writtenAgain',
          );
        }
      } on THCustomException catch (error) {
        // Mapiah refuses a file that gives an id twice as a whole.
        if (!error.message.contains('duplicate thID')) {
          failures.add('$error\n$text');
        }
      } catch (error, stack) {
        failures.add('$error\n$text\n$stack');
      }
    }

    expect(failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 20)));

  test('a damaged .th file is kept as it is', () {
    final math.Random random = math.Random(_seed);
    final List<String> failures = <String>[];
    final List<String> texts = <String>[
      ..._files((String path) => path.endsWith('.th')).map(_textOf).nonNulls,
      'survey a\n  centreline\n    data normal from to tape compass clino\n'
          '    1 2 3.5 40 -5\n    2 3 4 90 0 # end\n  endcentreline\n'
          '  map m -projection plan\n    a@b\n    break\n  endmap\n'
          '  surface\n    grid 0 0 1 1 2 2\n    1 2 3 4\n  endsurface\n'
          '  equate 1@a 2@b\nendsurvey a\n',
    ];

    for (int i = 0; i < 1500 * _rounds; i++) {
      final String text = _damage(texts[i % texts.length], random);

      try {
        final String written = THFileWriter().serialize(
          THFileParser().parseString(text),
        );

        if (written != text) {
          failures.add('CHANGED\n$text\n--- written\n$written');
        }
      } catch (error, stack) {
        failures.add('$error\n$text\n$stack');
      }
    }

    expect(failures, isEmpty);
  });

  test('a damaged configuration file is kept as it is', () {
    final math.Random random = math.Random(_seed);
    final List<String> failures = <String>[];
    final List<String> texts = <String>[
      ..._files((String path) => path.contains('thconfig'))
          .map(_textOf)
          .nonNulls,
      'encoding utf-8\nsource a.th\nsource\n  survey x\n  endsurvey\nendsource\n'
          'layout l\n  scale 1 500\n  code metapost\n    def x = enddef;\n'
          '  endcode\nendlayout\nselect m@x\nexport map -o a.pdf \\\n'
          '  -layout l\n',
    ];

    for (int i = 0; i < 1500 * _rounds; i++) {
      final String text = _damage(texts[i % texts.length], random);

      try {
        final String written = THConfigFileWriter().serialize(
          THConfigFileParser().parseString(text),
        );

        if (written != text) {
          failures.add('CHANGED\n$text\n--- written\n$written');
        }
      } catch (error, stack) {
        failures.add('$error\n$text\n$stack');
      }
    }

    expect(failures, isEmpty);
  });

  test('a damaged .xvi file gives an error instead of an exception', () {
    final math.Random random = math.Random(_seed);
    final List<String> failures = <String>[];
    final List<String> texts = _files((String path) => path.endsWith('.xvi'))
        .map(_textOf)
        .nonNulls
        .toList();

    for (int i = 0; i < 1500 * _rounds; i++) {
      final String text = _damage(texts[i % texts.length], random);

      try {
        XVIFileParser().parse(
          'damaged.xvi',
          fileBytes: Uint8List.fromList(utf8.encode(text)),
        );
      } catch (error, stack) {
        failures.add('$error\n$text\n$stack');
      }
    }

    expect(failures, isEmpty);
  });

  test('bytes that are no text at all never stop the parsers', () async {
    final math.Random random = math.Random(_seed);

    for (int i = 0; i < 200 * _rounds; i++) {
      final Uint8List bytes = Uint8List.fromList(
        List<int>.generate(random.nextInt(400), (_) => random.nextInt(256)),
      );

      mpLocator.mpGeneralController.reset();
      expect(
        await TH2FileParser().parse('noise.th2', fileBytes: bytes),
        isNotNull,
      );
      expect(XVIFileParser().parse('noise.xvi', fileBytes: bytes), isNotNull);
    }
  });
}
