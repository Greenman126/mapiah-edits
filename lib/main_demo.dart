// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:io';

import 'package:file/memory.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/auxiliary/mp_widgets_binding.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';
import 'package:mapiah/src/widgets/mp_material_app_widget.dart';
import 'package:mapiah/src/pages/th2_file_tabs_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Runs Mapiah in a browser over files kept in memory, to try the interface
/// styles without installing anything. Nothing is read from or written to the
/// device.
final class _MemoryIOOverrides extends IOOverrides {
  final MemoryFileSystem fs = MemoryFileSystem();

  @override
  File createFile(String path) => fs.file(path);
  @override
  Directory createDirectory(String path) => fs.directory(path);
  @override
  Directory getCurrentDirectory() => fs.currentDirectory;
  @override
  Directory getSystemTempDirectory() => fs.systemTempDirectory;
  @override
  Link createLink(String path) => fs.link(path);
  @override
  Future<FileSystemEntityType> fseGetType(String path, bool followLinks) =>
      fs.type(path, followLinks: followLinks);
  @override
  FileSystemEntityType fseGetTypeSync(String path, bool followLinks) =>
      fs.typeSync(path, followLinks: followLinks);
  @override
  Future<FileStat> stat(String path) => fs.stat(path);
  @override
  FileStat statSync(String path) => fs.statSync(path);
  @override
  bool fsWatchIsSupported() => false;
}

/// Absolute as Mapiah makes it, which in a browser starts with the page's
/// address.
final String _demoPath = p.normalize(p.absolute('cave', 'rabbit.th2'));

Future<void> main() async {
  final _MemoryIOOverrides overrides = _MemoryIOOverrides();

  IOOverrides.global = overrides;

  /// The page that shows this may not change its own address.
  setUrlStrategy(null);
  MPWidgetsBinding.ensureInitialized();
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  await mpLocator.mpSettingsController.initialized;
  mpLocator.mpSettingsController.setBool(
    MPSettingID.Main_TelemetryConsent,
    false,
  );

  /// The page has no way out to look for a newer version.
  await mpLocator.mpSettingsController.prefs.setInt(
    MPSettingID.Internal_LastUpdateCheckMS.name,
    DateTime.now().millisecondsSinceEpoch,
  );

  /// So that the first line drawn with a finger already looks good.
  MPLineFinish.current = MPLineFinish.smooth;

  /// `#workbench`, `#sketchbook`, `#radial` or `#classic` in the address.
  final String styleName = Uri.base.fragment;

  MPInterfaceStyles.current = MPInterfaceStyle.values.firstWhere(
    (MPInterfaceStyle style) => style.name == styleName,
    orElse: () => MPInterfaceStyle.workbench,
  );
  final String demo = await rootBundle.loadString('assets/demo/demo_th2.txt');

  overrides.fs.directory(p.dirname(_demoPath)).createSync(recursive: true);
  overrides.fs.file(_demoPath).writeAsStringSync(demo);
  mpLocator.mpFileSystem.createDirectorySync(
    p.dirname(_demoPath),
    recursive: true,
  );
  mpLocator.mpFileSystem.writeAsStringSync(_demoPath, demo);
  runApp(
    MPMaterialAppWidget(
      navigatorKey: mpLocator.mpGeneralController.mainWindow.navigatorKey,
      home: TH2FileTabsPage(th2FilePaths: <String>[_demoPath]),
    ),
  );
}
