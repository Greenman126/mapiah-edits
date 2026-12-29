// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Where a finished picture goes, in a browser: to the downloads, or to the
/// sharing sheet of a phone.
abstract final class MPPictureOutput {
  static const String _mimeType = 'image/png';

  /// The browser shows the picture as any other, with its own menu.
  static const bool savesFromView = true;

  static web.ShareData _shareData(Uint8List png, String fileName) =>
      web.ShareData(
        files: <web.File>[
          web.File(
            <web.BlobPart>[png.toJS].toJS,
            fileName,
            web.FilePropertyBag(type: _mimeType),
          ),
        ].toJS,
      );

  static bool canShare(String fileName) {
    try {
      return web.window.navigator.canShare(_shareData(Uint8List(1), fileName));
    } on Object {
      /// Many browsers of computers don't have it.
      return false;
    }
  }

  /// False when the browser refused, or the user gave up.
  static Future<bool> share(Uint8List png, String fileName) async {
    try {
      await web.window.navigator.share(_shareData(png, fileName)).toDart;

      return true;
    } on Object {
      return false;
    }
  }

  /// A browser doesn't say whether the download was allowed.
  static Future<bool> save(Uint8List png, String fileName) async {
    final String url = _urlOf(png);
    final web.HTMLAnchorElement link =
        web.document.createElement('a') as web.HTMLAnchorElement
          ..href = url
          ..download = fileName;

    web.document.body!.append(link);
    link
      ..click()
      ..remove();

    /// The download may start later.
    Future<void>.delayed(
      const Duration(minutes: 1),
      () => web.URL.revokeObjectURL(url),
    );

    return true;
  }

  static Widget view(Uint8List png, {required String label}) =>
      _MPWebPicture(key: ObjectKey(png), png: png, label: label);

  static String _urlOf(Uint8List png) => web.URL.createObjectURL(
    web.Blob(
      <web.BlobPart>[png.toJS].toJS,
      web.BlobPropertyBag(type: _mimeType),
    ),
  );
}

class _MPWebPicture extends StatefulWidget {
  final Uint8List png;
  final String label;

  const _MPWebPicture({required this.png, required this.label, super.key});

  @override
  State<_MPWebPicture> createState() => _MPWebPictureState();
}

class _MPWebPictureState extends State<_MPWebPicture> {
  late final String _url = MPPictureOutput._urlOf(widget.png);

  @override
  void dispose() {
    web.URL.revokeObjectURL(_url);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'img',
    onElementCreated: (Object element) {
      (element as web.HTMLImageElement)
        ..src = _url
        ..alt = widget.label
        ..style.setProperty('object-fit', 'contain')
        ..style.setProperty('width', '100%')
        ..style.setProperty('height', '100%')
        ..style.setProperty('-webkit-touch-callout', 'default');
    },
  );
}
