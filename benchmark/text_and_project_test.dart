// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda

/// Times opening files and projects, and what the text editors do while
/// typing: `flutter test benchmark/text_and_project_test.dart`
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/th2_text_editor_lexer.dart';
import 'package:mapiah/src/auxiliary/th2_text_validator.dart';
import 'package:mapiah/src/auxiliary/th_text_line_diff_aux.dart';
import 'package:mapiah/src/elements/xvi/xvi_file.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th_project_parser.dart';
import 'package:mapiah/src/mp_file_read_write/xvi_file_parser.dart';

import '../test/th_test_aux.dart';

const int _surveyCount = 150;
const int _shotsPerSurvey = 60;
const String _drawing = 'test/auxiliary/unused/FrozenDeep.th2';
const String _sketch = 'test/auxiliary/unused/FrozenDeep_p.xvi';

/// A project with [_surveyCount] surveys, each in its own file with
/// [_shotsPerSurvey] shots.
String _writeProject(Directory folder) {
  final StringBuffer root = StringBuffer('survey cave\n');

  for (int survey = 0; survey < _surveyCount; survey++) {
    final StringBuffer text = StringBuffer(
      'survey s$survey -title "Passage $survey"\n  centreline\n'
      '    date 2020.01.01\n    team "Ann B"\n    units tape metres\n'
      '    data normal from to tape compass clino left right up down\n',
    );

    for (int shot = 0; shot < _shotsPerSurvey; shot++) {
      text.writeln(
        '    $shot ${shot + 1} ${(shot % 9) + 1.25} ${(shot * 37) % 360} '
        '${(shot % 40) - 20} 0.5 1.2 2 0.3',
      );
    }
    text.write('  endcentreline\nendsurvey\n');
    File('${folder.path}/s$survey.th').writeAsStringSync(text.toString());
    root.writeln('  input s$survey.th');
    if (survey > 0) {
      root.writeln('  equate $_shotsPerSurvey@s${survey - 1} 0@s$survey');
    }
  }
  root.write('endsurvey\n');
  File('${folder.path}/cave.th').writeAsStringSync(root.toString());
  File('${folder.path}/thconfig')
      .writeAsStringSync('source cave.th\nexport map -o cave.pdf\n');

  return '${folder.path}/thconfig';
}

void main() {
  THTestAux.ensureTestEnvironment();

  test('text and projects', () async {
    MPLocator().appLocalizations = AppLocalizationsEn();

    final int repetitions = int.parse(
      Platform.environment['BENCH_REPS'] ?? '5',
    );
    final Directory folder = Directory.systemTemp.createTempSync('mapiah');

    addTearDown(() => folder.deleteSync(recursive: true));

    final String project = _writeProject(folder);
    final String drawing = File(_drawing).readAsStringSync();
    final Uint8List sketch = File(_sketch).readAsBytesSync();
    final List<String> before = drawing.split('\n');
    final math.Random random = math.Random(1);

    /// The same text with a line in 20 changed, as after a big edit.
    final String after = <String>[
      for (final String line in before)
        (random.nextInt(20) == 0) ? '$line #' : line,
    ].join('\n');
    final Map<String, Future<void> Function()> operations =
        <String, Future<void> Function()>{
          'load a project of $_surveyCount files': () async {
            expect(THProjectParser.loadProject(project).projectErrors, isEmpty);
          },
          'validate the text of a drawing': () => TH2TextValidator.validate(
            content: drawing.replaceAll('\r', ''),
            filename: _drawing,
            th2FileMPID: 1,
            lineEnding: '\n',
          ),
          'color the text of a drawing': () async => scanTH2EditorText(drawing),
          'compare two versions of a text': () async =>
              thTextLineDiff(saved: drawing, current: after),
          'read an XVI sketch': () async {
            final (XVIFile? file, bool _, List<String> _) = XVIFileParser()
                .parse(_sketch, fileBytes: sketch);

            expect(file, isNotNull);
          },
        };

    for (final MapEntry<String, Future<void> Function()> operation
        in operations.entries) {
      final List<double> times = <double>[];

      for (int i = 0; i < repetitions; i++) {
        final Stopwatch stopwatch = Stopwatch()..start();

        await operation.value();
        times.add(stopwatch.elapsedMicroseconds / 1000);
      }
      times.sort();
      // ignore: avoid_print
      print(
        'BENCH|text|${operation.key}|'
        '${times[times.length ~/ 2].toStringAsFixed(2)}',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
