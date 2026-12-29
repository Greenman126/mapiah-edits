// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/elements/th2_file.dart';

/// How to draw a line of a scrap that isn't one of the drawing being edited,
/// or isn't where it is drawn: without what helps to edit it, such as its
/// points, marks and highlights.
class MPForeignLinePainting {
  /// The file of the line.
  final TH2File th2File;

  /// Whether it is drawn mirrored, with its decorations on the other side.
  final bool isMirrored;

  const MPForeignLinePainting({
    required this.th2File,
    required this.isMirrored,
  });
}
