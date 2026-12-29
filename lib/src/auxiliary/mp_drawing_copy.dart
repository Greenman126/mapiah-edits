// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';
import 'dart:typed_data';

import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/mixins/mp_bounding_box_mixin.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/mp_file_read_write/th2_file_writer.dart';
import 'package:mapiah/src/painters/helpers/mp_base_layers_painters_aux.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// A drawing as it was at one moment, apart from the one being edited, to be
/// painted at any size: with all its scraps in use, none of them gray.
class MPDrawingCopy {
  static int _copies = 0;

  final TH2FileEditController _controller;

  MPDrawingCopy._(this._controller);

  TH2File get th2File => _controller.th2File;

  List<THScrap> get scraps => th2File.getScraps().toList();

  bool get hasImages => th2File.getImages().any(
    (MPRuntimeImageInsertConfigMixin image) => image.isVisible,
  );

  /// The contents of the drawing [controller] edits, as a save would write
  /// them now.
  static Uint8List contentsOf(TH2FileEditController controller) =>
      TH2FileWriter().toBytes(
        controller.th2File,
        includeEmptyLines: true,
        useOriginalRepresentation: true,
      );

  /// Reads [bytes], the contents of the file [filename] or of another version
  /// of it. Null when Mapiah can't draw them. The caller calls [dispose].
  static Future<MPDrawingCopy?> read({
    required String filename,
    required Uint8List bytes,
  }) async {
    /// A name of its own, so that nothing here is taken for the open file, in
    /// the same folder, where the paths of its images start.
    final TH2FileEditController controller = TH2FileEditControllerBase.create(
      p.join(p.dirname(filename), '.mapiah-copy-${_copies++}.th2'),
      fileBytes: bytes,
    )..isDrawingCopy = true;
    final TH2FileEditControllerCreateResult result = await controller.load();

    if (!result.isSuccessful) {
      controller.dispose();

      return null;
    }

    return MPDrawingCopy._(controller);
  }

  /// The scrap named [name], or null.
  THScrap? scrapNamed(String name) =>
      scraps.where((THScrap scrap) => scrap.thID == name).firstOrNull;

  /// What [scraps] take, in canvas coordinates, whose Y axis points up.
  Rect boundsOf(Iterable<THScrap> scraps) => scraps
      .map((THScrap scrap) => scrap.getBoundingBox(_controller)!)
      .reduce((Rect a, Rect b) => a.expandToInclude(b));

  Rect boundsOfElement(MPBoundingBoxMixin element) =>
      element.getBoundingBox(_controller)!;

  /// The length of a drawing unit of [scrap] and its unit, when it has a
  /// scale.
  ({double lengthUnitsPerPoint, String unit})? scaleOf(
    THScrap scrap, {
    required String Function(TH2FileEditController controller) unitOf,
  }) {
    _controller.setActiveScrap(scrap.mpID);

    return _controller.scrapHasScaleOption
        ? (
            lengthUnitsPerPoint: _controller.scrapLengthUnitsPerPoint,
            unit: unitOf(_controller),
          )
        : null;
  }

  /// Loads the images, for [paint] to have them.
  Future<void> loadImages() async {
    final List<Future<void>> loading = <Future<void>>[];

    _imagePainters(
      onImageLoading: (Future<void> image) => loading.add(
        /// One that can't be read is left out.
        image.catchError((Object _) {}),
      ),
    );
    await Future.wait(loading);
  }

  List<CustomPainter> _imagePainters({
    void Function(Future<void> image)? onImageLoading,
  }) {
    final List<CustomPainter> painters = <CustomPainter>[];

    MPBaseLayersPaintersAux(th2FileEditController: _controller)
        .addImagesPainters(
          painters: painters,
          operationImages: const <int, MPRuntimeImageInsertConfigMixin>{},
          onImageLoading: (_, Future<void> image) =>
              onImageLoading?.call(image),
        );

    return painters;
  }

  /// Paints [scraps] with [area], in canvas coordinates, in the middle of
  /// [size]. The sizes of the symbols are those of a screen with 100% zoom at
  /// [size].
  void paint(
    Canvas canvas,
    Size size, {
    required Rect area,
    required Iterable<THScrap> scraps,
    bool hasImages = false,
  }) {
    final double scale = scaleFor(area, size);

    _controller
      ..updateScreenSize(size)
      ..setCanvasView(center: area.center, scale: scale);
    canvas.save();
    _controller.transformCanvas(canvas);

    if (hasImages) {
      for (final CustomPainter painter in _imagePainters()) {
        painter.paint(canvas, size);
      }
    }

    /// Therion draws the first scrap over the ones after it.
    for (final THScrap scrap in scraps.toList().reversed) {
      /// The symbols follow the scale of the active scrap.
      _controller.setActiveScrap(scrap.mpID);

      final List<CustomPainter> painters = <CustomPainter>[];

      MPBaseLayersPaintersAux(th2FileEditController: _controller)
          .addActiveScrapPainters(
            parent: scrap,
            painters: painters,
            showDirectionTicks: false,
            notDrawnMPIDs: const <int>{},
          );

      for (final CustomPainter painter in painters) {
        painter.paint(canvas, size);
      }
    }
    canvas.restore();
  }

  /// The pixels of [size] for each canvas unit, with all of [area] in it.
  static double scaleFor(Rect area, Size size) {
    final double horizontal = size.width / area.width;
    final double vertical = size.height / area.height;

    return (horizontal < vertical) ? horizontal : vertical;
  }

  void dispose() => _controller.dispose();
}
