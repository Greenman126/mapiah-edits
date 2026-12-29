// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';

import 'th_test_aux.dart';

/// Every option and kind of element that Mapiah reads, for those that no
/// file of the test folder has.
const String _everything = r'''encoding utf-8
##XTHERION## xth_me_area_adjust -100 -100 200 200
##XTHERION## xth_me_area_zoom_to 100
##XTHERION## xth_me_image_insert {0 1 1.0} {0 {}} a.jpg 0 {}
# a comment
##MAPIAH## not_known_yet a b
comment
  several lines
endcomment
scrap s1 -projection [elevation 10] -scale [0 0 100 0 0 0 10 0 m] -author 2020.01.02 "Ana Maria/da Silva" -copyright 2021 "Someone" -cs UTM33 -flip horizontal -station-names "" @a.b -stations 1@a,2@a -title "a ""title""" -walls auto -sketch a.xvi 1 2 -attr x "y z"
point 1 2 station -name 1@a -id p1 -place top -scale xl -visibility off -clip on -align tl
point 1 2 label -text "a <br> b" -orientation 45 -context line wall
point 1 2 altitude -value [fix 1300 m]
point 1 2 altitude -value -
point 1 2 date -value 2020.03.04
point 1 2 dimensions -value [1 2 m]
point 1 2 passage-height -value [+3 -2 ft]
point 1 2 height -value [+3? m]
point 1 2 extra -dist [10 m] -from 1@a
point 1 2 continuation -explored [20 ft] -text "more"
point 1 2 section -scrap s2
point 1 2 u:thing -scale 2.5 -attr a 1 -attr b "2 3"
point 1 2 station:fixed
line wall:blocks -id l1 -close on -reverse on -outline in -place bottom
  0 0
    adjust horizontal
    mark m1
  100 0
    altitude [fix 12 m]
  110 10 120 20 130 30
    smooth on
    orientation 90
    l-size 20
    subtype debris
endline
join l1:end l1:0
line slope -border off
  0 0
  10 10
    direction point
endline
line arrow -head both
  0 0
  10 10
endline
line section -direction both
  0 0
  10 10
endline
line contour -gradient center
  0 0
    gradient point
  10 10
endline
line rope -rebelays off -anchors on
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

area water -id a1 -place bottom -visibility on -clip off
  l1
endarea
endscrap s1
scrap s2 -scale 200 -projection plan
endscrap
''';

void main() {
  THTestAux.ensureTestEnvironment();

  setUp(() {
    MPLocator().appLocalizations = AppLocalizationsEn();
    MPLocator().mpGeneralController.reset();
  });

  /// [_everything] and the .th2 files of the test folder, also those that
  /// Mapiah reads with problems.
  Future<List<(String, TH2File)>> readFiles() async {
    final List<(String, Uint8List)> contents = <(String, Uint8List)>[
      ('everything.th2', Uint8List.fromList(utf8.encode(_everything))),
      for (final FileSystemEntity file in Directory(
        'test/auxiliary',
      ).listSync(recursive: true))
        if ((file is File) &&
            file.path.endsWith('.th2') &&
            (file.lengthSync() < 100000))
          (file.path, file.readAsBytesSync()),
    ];
    final List<(String, TH2File)> files = <(String, TH2File)>[];

    for (final (String name, Uint8List bytes) in contents) {
      try {
        final (TH2File file, bool _, List<String> errors) =
            await TH2FileParser().parse(name, fileBytes: bytes);

        if (name == 'everything.th2') {
          expect(errors, isEmpty);
        }
        files.add((name, file));
      } on TestFailure {
        rethrow;
      } on Exception {
        // Files made to be refused.
        continue;
      }
    }

    expect(files.length, greaterThan(100));

    return files;
  }

  test('every element and option equals its copy and what is read back from '
      'its JSON', () async {
    final Set<String> failures = <String>{};
    final Set<THCommandOptionType> optionTypes = <THCommandOptionType>{};
    final Set<THElementType> elementTypes = <THElementType>{};

    for (final (String name, TH2File file) in await readFiles()) {
      for (final THElement element in file.elements.values) {
        elementTypes.add(element.elementType);

        final String json = element.toJson();
        final THElement read = THElement.fromMap(
          jsonDecode(json) as Map<String, dynamic>,
        );
        final THElement copy = element.copyWith();
        final String label = '${element.elementType} of $name';

        if (read != element) {
          failures.add('$label: read differs');
        } else if (read.hashCode != element.hashCode) {
          failures.add('$label: hash of read differs');
        }
        if (read.toJson() != json) {
          failures.add('$label: JSON of read differs');
        }
        if (copy != element) {
          failures.add('$label: copy differs');
        } else if (copy.hashCode != element.hashCode) {
          failures.add('$label: hash of copy differs');
        }
        if (copy.toJson() != json) {
          failures.add('$label: JSON of copy differs');
        }

        if (element is! THHasOptionsMixin) {
          continue;
        }

        for (final THCommandOption option in <THCommandOption>[
          ...element.optionsMap.values,
          ...element.attrOptionsMap.values,
        ]) {
          final THCommandOption readOption = THCommandOption.fromMap(
            jsonDecode(option.toJson()) as Map<String, dynamic>,
          );
          final THCommandOption copiedOption = option.copyWith();

          optionTypes.add(option.type);
          for (final THCommandOption other in <THCommandOption>[
            readOption,
            copiedOption,
          ]) {
            if ((other != option) ||
                (other.hashCode != option.hashCode) ||
                (other.toJson() != option.toJson()) ||
                (other.specToFile() != option.specToFile())) {
              failures.add(
                '${option.type}: ${option.toJson()} is not '
                '${other.toJson()}',
              );
            }
          }
        }
      }
    }

    expect(failures, isEmpty);
    expect(
      THCommandOptionType.values.toSet().difference(optionTypes),
      // No parser makes it.
      <THCommandOptionType>{THCommandOptionType.unrecognizedCommandOption},
    );
    expect(
      THElementType.values.toSet().difference(elementTypes),
      // Its two kinds have types of their own.
      <THElementType>{THElementType.lineSegment},
    );
  });

  test(
    'a file read back from its JSON, or copied, is written the same',
    () async {
      final Set<String> failures = <String>{};

      for (final (String name, TH2File file) in await readFiles()) {
        final String written = TH2FileWriter().serialize(file);
        final TH2File read = TH2File.fromJson(file.toJson());
        final TH2File copy = file.copyWith();

        if (TH2FileWriter().serialize(read) != written) {
          failures.add('$name: read is written differently');
        }
        if (TH2FileWriter().serialize(copy) != written) {
          failures.add('$name: copy is written differently');
        }
        if (read != file) {
          failures.add('$name: read differs');
        }
        if (copy != file) {
          failures.add('$name: copy differs');
        }
      }

      expect(failures, isEmpty);
    },
  );
}
