// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_platform.dart';
import 'package:material_ui/material_ui.dart';

/// Where a finished picture goes, on a computer or phone. See
/// `mp_picture_output_web.dart` for browsers.
abstract final class MPPictureOutput {
  /// Whether [share] can do something here.
  static bool canShare(String fileName) => false;

  /// Whether a long press on [view] offers to save the picture.
  static const bool savesFromView = false;

  static Future<bool> share(Uint8List png, String fileName) async => false;

  /// Asks where to save [png]. False when the user gave up.
  static Future<bool> save(Uint8List png, String fileName) async {
    final Uri? uri = await FilePicker.saveFile(
      fileName: fileName,
      dialogTitle: mpLocator.appLocalizations.mpExportPictureTitle,
      bytes: png,
    );

    if (uri == null) {
      return false;
    }

    /// The system's own dialog writes it on phones, not on every computer.
    if (MPPlatform.isLinux || MPPlatform.isMacOS || MPPlatform.isWindows) {
      await mpLocator.mpFileSystem.writeAsBytes(
        uri.toFilePath(),
        png,
        flush: true,
      );
    }

    return true;
  }

  static Widget view(Uint8List png, {required String label}) =>
      Image.memory(png, fit: BoxFit.contain, semanticLabel: label);
}
