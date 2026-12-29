// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter/widgets.dart';

/// Stands in for `mp_multi_window_main.dart` on the web, where Flutter's
/// multi-window code doesn't compile because it needs `dart:ffi`.
void mpEnableWindowing() {}

void mpRunMultiWindowApp({
  required Widget Function() buildMainWindowHome,
  required VoidCallback onResume,
}) {
  throw UnsupportedError('The web shows a single window.');
}
