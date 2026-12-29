// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';
import 'dart:typed_data';

import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/picture_export/mp_picture_export.dart';
import 'package:mapiah/src/picture_export/mp_picture_output.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Opens the window that makes a picture of the drawing in [controller].
Future<void> showMPPictureExport(
  BuildContext context,
  TH2FileEditController controller,
) => showDialog<void>(
  context: context,
  builder: (BuildContext context) {
    final Widget content = MPPictureExportDialog(controller: controller);

    return (MediaQuery.sizeOf(context).shortestSide < _fullScreenBelow)
        ? Dialog.fullscreen(child: SafeArea(child: content))
        : Dialog(
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860, maxHeight: 760),
              child: content,
            ),
          );
  },
);

const double _fullScreenBelow = 600;

class MPPictureExportDialog extends StatefulWidget {
  final TH2FileEditController controller;

  const MPPictureExportDialog({required this.controller, super.key});

  @override
  State<MPPictureExportDialog> createState() => _MPPictureExportDialogState();
}

class _MPPictureExportDialogState extends State<MPPictureExportDialog> {
  static const double _touchSize = 48;

  /// The value of the menu for all the scraps, which no scrap can have as
  /// name.
  static const String _wholeDrawing = '';

  MPDrawingCopy? _copy;
  MPPictureOptions _options = const MPPictureOptions();

  /// The finished picture, with [_options].
  Uint8List? _png;
  bool _hasFailed = false;
  String? _message;

  /// Counts the pictures asked for: only the last one is shown.
  int _request = 0;

  String get _title =>
      p.basenameWithoutExtension(widget.controller.th2File.filename);

  String get _fileName => (_options.scrapName == null)
      ? '$_title.png'
      : '$_title-${_options.scrapName}.png';

  @override
  void initState() {
    super.initState();
    unawaited(_readDrawing());
  }

  @override
  void dispose() {
    _request++;
    _copy?.dispose();
    super.dispose();
  }

  Future<void> _readDrawing() async {
    MPDrawingCopy? copy;

    try {
      copy = await MPDrawingCopy.read(
        filename: widget.controller.th2File.filename,
        bytes: MPDrawingCopy.contentsOf(widget.controller),
      );
    } on Object catch (error, stackTrace) {
      mpLocator.mpLog.e(
        'Failed to copy the drawing',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (!mounted) {
      copy?.dispose();

      return;
    }

    if ((copy == null) || copy.scraps.isEmpty) {
      copy?.dispose();
      setState(() => _hasFailed = true);

      return;
    }

    _copy = copy;
    await _draw(_options);
  }

  Future<void> _draw(MPPictureOptions options) async {
    final int request = ++_request;

    setState(() {
      _options = options;
      _png = null;
      _hasFailed = false;
      _message = null;
    });

    /// Lets the choice show before the work starts.
    await Future<void>.delayed(const Duration(milliseconds: 30));

    if (!mounted || (request != _request)) {
      return;
    }

    Uint8List? png;

    try {
      png = await MPPictureExport.png(_copy!, options, title: _title);
    } on Object catch (error, stackTrace) {
      mpLocator.mpLog.e(
        'Failed to draw the picture',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (mounted && (request == _request)) {
      setState(() {
        _png = png;
        _hasFailed = png == null;
      });
    }
  }

  Future<void> _save(Uint8List png) async {
    final AppLocalizations texts = mpLocator.appLocalizations;
    String? message;

    try {
      if (await MPPictureOutput.save(png, _fileName)) {
        message = MPPictureOutput.savesFromView
            ? texts.mpExportPictureDownloaded(_fileName)
            : texts.mpExportPictureSaved;
      }
    } on Object catch (error, stackTrace) {
      mpLocator.mpLog.e(
        'Failed to save the picture',
        error: error,
        stackTrace: stackTrace,
      );
      message = texts.mpExportPictureSaveFailed;
    }

    if (mounted) {
      setState(() => _message = message);
    }
  }

  Future<void> _share(Uint8List png) async {
    final bool isShared = await MPPictureOutput.share(png, _fileName);

    if (mounted && !isShared) {
      setState(
        () => _message = mpLocator.appLocalizations.mpExportPictureNotShared,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = mpLocator.appLocalizations;
    final ThemeData theme = Theme.of(context);
    final Uint8List? png = _png;
    final String? message = _message;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  texts.mpExportPictureTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const ValueKey<String>('MPPictureExportClose'),
                constraints: const BoxConstraints.tightFor(
                  width: _touchSize,
                  height: _touchSize,
                ),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(child: _preview(texts, png)),
            ),
          ),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Semantics(liveRegion: true, child: Text(message)),
          ),
        if (_copy != null) _choices(texts, _copy!),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: 12,
            overflowSpacing: 8,
            children: <Widget>[
              if (MPPictureOutput.canShare(_fileName))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(96, _touchSize),
                  ),
                  onPressed: (png == null)
                      ? null
                      : () => unawaited(_share(png)),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(texts.mpExportPictureShare),
                ),
              FilledButton.icon(
                key: const ValueKey<String>('MPPictureExportSave'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(96, _touchSize),
                ),
                onPressed: (png == null) ? null : () => unawaited(_save(png)),
                icon: const Icon(Icons.download_outlined),
                label: Text(texts.mpExportPictureSave),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview(AppLocalizations texts, Uint8List? png) {
    if (_hasFailed) {
      return Text(texts.mpExportPictureFailed, textAlign: TextAlign.center);
    }

    if (png == null) {
      return const CircularProgressIndicator();
    }

    return MPPictureOutput.view(png, label: _title);
  }

  Widget _choices(AppLocalizations texts, MPDrawingCopy copy) {
    final List<THScrap> scraps = copy.scraps;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (scraps.length > 1)
            DropdownButton<String>(
              key: const ValueKey<String>('MPPictureExportScrap'),
              isExpanded: true,
              itemHeight: _touchSize,
              value: _options.scrapName ?? _wholeDrawing,
              items: <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(
                  value: _wholeDrawing,
                  child: Text(texts.mpExportPictureAllScraps),
                ),
                for (final THScrap scrap in scraps)
                  DropdownMenuItem<String>(
                    value: scrap.thID,
                    child: Text(
                      texts.mpExportPictureOneScrap(scrap.thID),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (String? name) => unawaited(
                _draw(
                  _options.copyWith(
                    scrapName: () => (name == _wholeDrawing) ? null : name,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          SegmentedButton<MPPictureSize>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, _touchSize),
            ),
            segments: <ButtonSegment<MPPictureSize>>[
              for (final MPPictureSize size in MPPictureSize.values)
                ButtonSegment<MPPictureSize>(
                  value: size,
                  label: Text(switch (size) {
                    MPPictureSize.small => texts.mpExportPictureSizeSmall,
                    MPPictureSize.medium => texts.mpExportPictureSizeMedium,
                    MPPictureSize.large => texts.mpExportPictureSizeLarge,
                  }),
                ),
            ],
            selected: <MPPictureSize>{_options.size},
            onSelectionChanged: (Set<MPPictureSize> size) =>
                unawaited(_draw(_options.copyWith(size: size.single))),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(texts.mpExportPictureCaption),
            value: _options.hasCaption,
            onChanged: (bool value) =>
                unawaited(_draw(_options.copyWith(hasCaption: value))),
          ),
          if (copy.hasImages)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(texts.mpExportPictureImages),
              value: _options.hasImages,
              onChanged: (bool value) =>
                  unawaited(_draw(_options.copyWith(hasImages: value))),
            ),
        ],
      ),
    );
  }
}
