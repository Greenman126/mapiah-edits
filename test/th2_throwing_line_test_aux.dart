// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_parser.dart';

/// A line of a `.th2` file that makes the parser throw an unexpected
/// exception, once a test calls [throwOnTH2ThrowingLine]. No text does it by
/// itself: what is wrong in a file is a problem on its line.
const String th2ThrowingLine = '# this line makes the parser throw';

/// Makes the parser throw at [th2ThrowingLine] until the end of the test.
void throwOnTH2ThrowingLine() {
  TH2FileParser.beforeLineForTesting = (String line) {
    if (line.trim() == th2ThrowingLine) {
      throw StateError('forced failure in a line');
    }
  };
  addTearDown(() => TH2FileParser.beforeLineForTesting = null);
}
