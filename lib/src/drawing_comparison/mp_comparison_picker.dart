// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/auxiliary/mp_file_system.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/drawing_comparison/mp_comparison_page.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Asks for the version to compare the drawing in [controller] with, then
/// opens the page that compares them.
Future<void> showMPComparison(
  BuildContext context,
  TH2FileEditController controller,
) async {
  final NavigatorState navigator = Navigator.of(context);
  final (String, Uint8List)? version =
      await showModalBottomSheet<(String, Uint8List)>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => MPComparisonPicker(controller: controller),
      );

  if ((version == null) || !navigator.mounted || controller.isDisposed) {
    return;
  }

  final (String name, Uint8List bytes) = version;

  await navigator.push<void>(
    MaterialPageRoute<void>(
      builder: (_) => MPComparisonPage(
        filename: controller.th2File.filename,
        before: bytes,
        after: MPDrawingCopy.contentsOf(controller),
        beforeName: name,
      ),
    ),
  );
}

/// The versions there are to compare a drawing with. Closes with the name and
/// the contents of the chosen one.
class MPComparisonPicker extends StatefulWidget {
  final TH2FileEditController controller;

  const MPComparisonPicker({required this.controller, super.key});

  @override
  State<MPComparisonPicker> createState() => _MPComparisonPickerState();
}

class _MPComparisonPickerState extends State<MPComparisonPicker> {
  /// The other drawings in the folder, null while it is read.
  List<String>? _others;
  bool _hasFailed = false;

  String get _filename => widget.controller.th2File.filename;
  MPFileSystem get _fileSystem => widget.controller.fileSystem;

  @override
  void initState() {
    super.initState();
    unawaited(_list());
  }

  Future<void> _list() async {
    List<String> others = const <String>[];

    if (!widget.controller.th2File.isNewFile) {
      try {
        others =
            <String>[
              for (final MPFileSystemEntry entry
                  in await _fileSystem.listDirectory(p.dirname(_filename)))
                if ((entry.type == MPFileSystemEntityType.file) &&
                    (p.extension(entry.path).toLowerCase() ==
                        mpTH2FileExtension) &&
                    !p.equals(entry.path, _filename))
                  entry.path,
            ]..sort(
              (String a, String b) =>
                  a.toLowerCase().compareTo(b.toLowerCase()),
            );
      } on Object catch (error) {
        mpLocator.mpLog.w(
          'Failed to list the folder of the drawing',
          error: error,
        );
      }
    }

    if (mounted) {
      setState(() => _others = others);
    }
  }

  Future<void> _choose(String name, Future<Uint8List> Function() read) async {
    Uint8List? bytes;

    try {
      bytes = await read();
    } on Object catch (error) {
      mpLocator.mpLog.w('Failed to read the other version', error: error);
    }

    if (!mounted) {
      return;
    }

    if (bytes == null) {
      setState(() => _hasFailed = true);
    } else {
      Navigator.of(context).pop((name, bytes));
    }
  }

  Future<void> _chooseOther() async {
    final PlatformFile? file;

    try {
      file = await FilePicker.pickFile();
    } on Object catch (error) {
      mpLocator.mpLog.w('Failed to choose the other version', error: error);
      if (mounted) {
        setState(() => _hasFailed = true);
      }

      return;
    }

    if (file != null) {
      await _choose(file.name, file.readAsBytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = mpLocator.appLocalizations;
    final TextTheme fonts = Theme.of(context).textTheme;
    final bool hasUnsaved =
        widget.controller.hasUnsavedChanges &&
        !widget.controller.th2File.isNewFile;
    final List<String>? others = _others;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(texts.mpComparePickTitle, style: fonts.titleLarge),
          ),
          if (_hasFailed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                texts.mpCompareFailed,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ListTile(
            key: const ValueKey<String>('MPComparisonLastSaved'),
            leading: const Icon(Icons.save_outlined),
            title: Text(texts.mpCompareLastSaved),
            subtitle: Text(
              hasUnsaved
                  ? texts.mpCompareLastSavedHint
                  : texts.mpCompareNoUnsaved,
            ),
            enabled: hasUnsaved,
            onTap: () => _choose(
              texts.mpCompareLastSaved,
              () => _fileSystem.readAsBytes(_filename),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(texts.mpCompareSameFolder, style: fonts.titleSmall),
          ),
          if (others == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (others.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(texts.mpCompareNoOthers),
            )
          else
            for (final String path in others)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(p.basename(path)),
                onTap: () => _choose(
                  p.basename(path),
                  () => _fileSystem.readAsBytes(path),
                ),
              ),

          /// The page of the web version can't open the files of the device.
          if (!kIsWeb)
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(texts.mpCompareOtherFile),
              onTap: _chooseOther,
            ),
        ],
      ),
    );
  }
}
