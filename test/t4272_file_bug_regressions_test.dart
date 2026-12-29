// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_data/th_data_file.dart';
import 'package:mapiah/src/elements/th_data/th_survey.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/mp_file_read_write/th_config_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th_config_file_writer.dart';
import 'package:mapiah/src/mp_file_read_write/th_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th_file_writer.dart';

import 'th_test_aux.dart';

/// Bugs that the damaged files of t4269 found, each one with the shortest file
/// that showed it.
void main() {
  THTestAux.ensureTestEnvironment();

  setUp(() {
    MPLocator().appLocalizations = AppLocalizationsEn();
    MPLocator().mpGeneralController.reset();
  });

  Future<(TH2File, TH2FileParser, bool)> read(String text) async {
    final TH2FileParser parser = TH2FileParser();
    final (TH2File file, bool isSuccessful, List<String> _) = await parser
        .parse('bugs.th2', fileBytes: Uint8List.fromList(utf8.encode(text)));

    return (file, parser, isSuccessful);
  }

  /// [lines] in a scrap, read and written anew, as after changing them.
  Future<String> rewritten(String lines) async {
    final (TH2File file, _, bool isSuccessful) = await read(
      'encoding utf-8\nscrap s\n${lines}endscrap\n',
    );

    expect(isSuccessful, isTrue, reason: lines);

    return TH2FileWriter()
        .serialize(file)
        .split('\n')
        .where(
          (String line) =>
              line.isNotEmpty &&
              !line.startsWith('encoding') &&
              !line.contains('scrap'),
        )
        .map((String line) => '${line.trim()}\n')
        .join();
  }

  group('what Mapiah writes can be read again:', () {
    for (final String option in <String>[
      'continuation -explored 10m',
      'continuation -explored [10 m]',
      'continuation -explored "10 m"',
      'extra -dist [ 10 m ]',
      'extra -dist [452 ft]',
    ]) {
      test(option, () async {
        final String written = await rewritten('point 1 2 $option\n');

        expect(await rewritten(written), written);
      });
    }

    for (final String label in <String>['#1', 'a\tb', '[x', r'a\']) {
      test('the text $label', () async {
        final String point = 'point 1 2 label -text "$label"\n';

        expect(await rewritten('${point}point 3 4 station\n'), contains(point));
      });
    }

    test('a quote in the name of an author', () async {
      const String scrap =
          'scrap s -author 2022.02.13 "Ana ""Nana""/da Silva"\n';
      final (TH2File file, _, _) = await read('encoding UTF-8\n$scrap');

      expect(TH2FileWriter().serialize(file), contains(scrap));
    });

    test('a long comment does not grow', () async {
      final String comment = '# ${'a long comment ' * 20}'.trim();

      final String written = await rewritten('$comment\n');

      expect(written.replaceAll(RegExp(r'\\\n\s*'), ''), '$comment\n');
      expect(await rewritten(written), written);
    });

    test('a comment does not take the next line', () async {
      final String written = await rewritten(
        '# comment \\\\\n\npoint 1 2 station\n',
      );

      expect(written, '# comment\npoint 1 2 station\n');
    });

    test('a command of a later version of Mapiah', () async {
      const String command = '##MAPIAH## future_v9 {a=1;b=2}';
      final (TH2File file, _, _) = await read('encoding UTF-8\n$command\n');

      expect(TH2FileWriter().serialize(file), contains(command));
    });
  });

  test('a first point given twice, with a subtype on the second', () async {
    final String written = await rewritten(
      'line water-flow\n0 0\n0 0\nsubtype conjectural\n9 9\nendline\n',
    );

    expect(written, contains('subtype conjectural'));
    expect(await rewritten(written), written);
  });

  test('a number that does not fit in a double is a problem', () async {
    final (_, TH2FileParser parser, bool isSuccessful) = await read(
      'encoding utf-8\nscrap s\npoint 1 1e999 station\nendscrap\n',
    );

    expect(isSuccessful, isFalse);
    expect(parser.problems.single.lineNumber, 3);
  });

  test('an image line that is cut off is a problem', () async {
    final (_, TH2FileParser parser, bool isSuccessful) = await read(
      'encoding utf-8\n##MAPIAH## image_insert_v1 {format=raster;filena\n',
    );

    expect(isSuccessful, isFalse);
    expect(parser.problems.single.lineNumber, 2);
  });

  group('a .th file is written as it was read:', () {
    for (final (String name, String text) in <(String, String)>[
      ('without endsurvey', 'survey a\n  equate 1 2\n'),
      ('with nested surveys left open', 'survey a\nsurvey b\nendsurvey\n'),
      ('with an endsurvey too many', 'survey a\nendsurvey\nendsurvey a\nx\n'),
      ('with a line that is not a command', 'survey a\n[\n""\nendsurvey\n'),
      ('with a survey without an id', 'survey\nequate 1 2\nendsurvey\n'),
      ('with an empty line after a backslash', 'equate 1 2\n\\\n\n'),
    ]) {
      test(name, () {
        expect(
          THFileWriter().serialize(THFileParser().parseString(text)),
          text,
        );
      });
    }

    test('and a survey made by Mapiah gets its endsurvey', () {
      final THDataFile file = THDataFile(filename: 'new.th', lineEnding: '\n');

      file.elements.add(THSurvey(surveyId: 'a'));
      expect(THFileWriter().serialize(file), 'survey a\nendsurvey');
    });
  });

  test('a configuration file keeps an empty line after a backslash', () {
    const String text = 'source a.th\n\\\n\n';

    expect(
      THConfigFileWriter().serialize(THConfigFileParser().parseString(text)),
      text,
    );
  });
}
