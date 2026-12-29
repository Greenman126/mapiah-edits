// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_wall_check_aux.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';

import 'th_test_aux.dart';

/// One drawing unit is 1 cm: gaps up to 25 units are mistakes.
const String _scale = '-scale [1 0.01 m]';

String _line(String points, {String type = 'wall', String options = ''}) =>
    'line $type $options\n${points.split(', ').map((String p) => '  $p\n').join()}endline';

void main() {
  final bool isEnvironmentReady = THTestAux.ensureTestEnvironment();

  if (!isEnvironmentReady) {
    throw StateError('The test environment could not be initialized.');
  }

  final MPLocator mpLocator = MPLocator();

  setUp(() {
    mpLocator.appLocalizations = AppLocalizationsEn();
    mpLocator.mpGeneralController.reset();
  });

  Future<MPWallCheck> check(
    List<String> lines, {
    String scrapOptions = _scale,
    bool isLineInProgress = false,
  }) async {
    final TH2FileEditController controller = mpLocator.mpGeneralController
        .getTH2FileEditController(
          filename: '/tmp/mapiah-t4310.th2',
          fileBytes: Uint8List.fromList(
            utf8.encode(
              'encoding utf-8\nscrap s1 $scrapOptions\n'
              '${lines.join('\n')}\nendscrap\n',
            ),
          ),
        );

    await controller.load();
    expect(controller.isBroken, isFalse);

    final TH2File th2File = controller.th2File;

    return MPWallCheckAux.check(
      th2File.getScraps().single,
      th2File: th2File,
      isLineInProgress: isLineInProgress,
    );
  }

  const String room = '0 0, 1000 0, 1000 1000, 0 1000, 0 0';

  group('crossings', () {
    /// The lines of each scrap, and where they cross.
    final Map<String, (List<String>, List<Offset>)> cases =
        <String, (List<String>, List<Offset>)>{
          'none in a closed room': (<String>[_line(room)], <Offset>[]),
          'a wall that crosses itself': (
            <String>[_line('0 0, 1000 1000, 1000 0, 0 1000, 0 0')],
            <Offset>[const Offset(500, 500)],
          ),
          'a small loop, of which Therion says nothing': (
            <String>[
              _line(
                '0 0, 520 0, 520 100, 480 100, 480 -100, 1000 -100, '
                '1000 1000, 0 1000, 0 0',
              ),
            ],
            <Offset>[const Offset(480, 0)],
          ),
          'a curve that crosses itself': (
            <String>[_line('0 0, 1500 1000 -500 1000 1000 0')],
            <Offset>[const Offset(500, 428.6)],
          ),
          'two walls of a single straight line segment': (
            <String>[_line('0 0, 1000 1000'), _line('0 1000, 1000 0')],
            <Offset>[const Offset(500, 500)],
          ),
          'two walls through the same line point': (
            <String>[
              _line('0 0, 500 500, 1000 1000'),
              _line('0 1000, 500 500, 1000 0'),
            ],
            <Offset>[const Offset(500, 500)],
          ),
          'a wall through the line point of another one': (
            <String>[_line('0 0, 500 500, 1000 1000'), _line('0 1000, 1000 0')],
            <Offset>[const Offset(500, 500)],
          ),
          'a pillar that goes out of the room': (
            <String>[
              _line(room),
              _line(
                '900 400, 1100 400, 1100 600, 900 600, 900 400',
                options: '-outline in',
              ),
            ],
            <Offset>[const Offset(1000, 400), const Offset(1000, 600)],
          ),
          'none where walls only touch at a line point': (
            <String>[
              _line('0 0, 500 500, 1000 0'),
              _line('0 1000, 500 500, 1000 1000'),
            ],
            <Offset>[],
          ),
          'none where a wall ends at the middle of another one': (
            <String>[_line(room), _line('1000 500, 1500 500, 1500 0, 1000 0')],
            <Offset>[],
          ),
          'none where a wall goes 1 cm through the one it ends at': (
            <String>[_line(room), _line('999 500, 1500 500, 1500 0, 999 10')],
            <Offset>[],
          ),
          'none where two rooms share a wall': (
            <String>[
              _line(room),
              _line('1000 1000, 1000 0, 2000 0, 2000 1000, 1000 1000'),
            ],
            <Offset>[],
          ),
          'none of lines that are not of the outline': (
            <String>[
              _line(room),
              _line('500 500, 1500 500', options: '-outline none'),
              _line('500 600, 1500 600', type: 'border'),
            ],
            <Offset>[],
          ),
        };

    for (final MapEntry<String, (List<String>, List<Offset>)> entry
        in cases.entries) {
      test(entry.key, () async {
        final (List<String> lines, List<Offset> expected) = entry.value;
        final List<Offset> found = <Offset>[
          for (final MPWallProblem problem in (await check(lines)).problems)
            if (problem.kind == MPWallProblemKind.crossing) problem.position,
        ]..sort((Offset a, Offset b) => a.dy.compareTo(b.dy));

        expect(found, hasLength(expected.length));
        for (int i = 0; i < found.length; i++) {
          expect((found[i] - expected[i]).distance, lessThan(1));
        }
      });
    }

    test('are found while a line is being drawn', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 1000 1000'),
        _line('0 1000, 1000 0'),
      ], isLineInProgress: true);

      expect(wallCheck.problems.single.kind, MPWallProblemKind.crossing);
      expect(wallCheck.openings, isEmpty);
    });
  });

  group('open walls', () {
    test('a passage has two openings and no problem', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 1000 0'),
        _line('0 100, 1000 100'),
      ]);

      expect(wallCheck.problems, isEmpty);
      expect(wallCheck.openings, hasLength(2));
    });

    test('a gap too small for a caver is a problem', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 1000 0, 1000 1000, 0 1000, 0 20'),
      ]);

      expect(wallCheck.problems.single, (
        kind: MPWallProblemKind.gap,
        position: const Offset(0, 10),
      ));
      expect(wallCheck.openings, isEmpty);
    });

    test('a gap that cannot be seen is not', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 1000 0, 1000 1000, 0 1000, 0 1'),
      ]);

      expect(wallCheck.isEmpty, isTrue);
    });

    test('the scale of the scrap says how small a gap is', () async {
      final List<String> lines = <String>[
        _line('0 0, 1000 0, 1000 1000, 0 1000, 0 20'),
      ];

      for (final (String scrapOptions, bool isGap) in <(String, bool)>[
        ('-scale [100 1 m]', true),
        ('-scale [0 0 1000 0 0 0 10 0 m]', true),
        ('-scale [1 cm]', true),
        ('-scale [1 in]', false),
        ('-scale [1 m]', false),
        ('-scale [0 0 0 0 0 0 10 0 m]', false),
        ('', false),
      ]) {
        final MPWallCheck wallCheck = await check(
          lines,
          scrapOptions: scrapOptions,
        );

        expect(
          wallCheck.problems.isNotEmpty,
          isGap,
          reason: 'scrap $scrapOptions',
        );
        expect(wallCheck.openings.isNotEmpty, !isGap);
        mpLocator.mpGeneralController.reset();
      }
    });

    test('are not looked for while a line is being drawn', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 1000 0, 1000 1000, 0 1000, 0 20'),
      ], isLineInProgress: true);

      expect(wallCheck.isEmpty, isTrue);
    });

    test('a closing line through a wall is a problem', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 1000 0, 1000 100, 800 100, 800 50'),
        _line('0 300, 1200 300, 1200 50'),
      ]);

      expect(wallCheck.problems.single, (
        kind: MPWallProblemKind.closingLineCrossing,
        position: const Offset(1000, 50),
      ));
    });

    test('a single wall that meanders is not finished, not wrong', () async {
      final MPWallCheck wallCheck = await check(<String>[
        _line('0 0, 300 500, 600 -500, 1000 0'),
      ]);

      expect(wallCheck.problems, isEmpty);
      expect(wallCheck.openings, hasLength(1));
    });
  });
}
