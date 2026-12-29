// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/auxiliary/mp_numeric_aux.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:material_ui/material_ui.dart';

/// How big the picture is, by the pixels of its longest side.
enum MPPictureSize {
  small(1200),
  medium(2400),

  /// Browsers of many phones can't draw more than 4096.
  large(4000);

  final int longestSide;

  const MPPictureSize(this.longestSide);
}

/// What the picture shows.
@immutable
class MPPictureOptions {
  /// The name of the scrap to draw, or null for all of them.
  final String? scrapName;
  final MPPictureSize size;
  final bool hasImages;

  /// The name of the drawing and its graphical scale, under it.
  final bool hasCaption;

  const MPPictureOptions({
    this.scrapName,
    this.size = MPPictureSize.medium,
    this.hasImages = false,
    this.hasCaption = true,
  });

  MPPictureOptions copyWith({
    String? Function()? scrapName,
    MPPictureSize? size,
    bool? hasImages,
    bool? hasCaption,
  }) => MPPictureOptions(
    scrapName: (scrapName == null) ? this.scrapName : scrapName(),
    size: size ?? this.size,
    hasImages: hasImages ?? this.hasImages,
    hasCaption: hasCaption ?? this.hasCaption,
  );
}

/// Draws a [MPDrawingCopy] as a PNG picture.
abstract final class MPPictureExport {
  /// The longest side in logical pixels, whatever [MPPictureSize] is: more
  /// pixels make the same picture sharper, not its lines thinner.
  static const double _logicalSide = 1000;
  static const double _margin = 28;
  static const double _captionHeight = 52;

  /// The graphical scale takes about this part of the width.
  static const double _scaleWidthFactor = 0.22;

  /// A drawing with almost no height or width still gets a picture that can
  /// be seen.
  static const double _minSideFactor = 0.3;

  static Future<Uint8List> png(
    MPDrawingCopy copy,
    MPPictureOptions options, {
    required String title,
  }) async {
    if (options.hasImages) {
      await copy.loadImages();
    }

    final Iterable<THScrap> scraps = _scrapsOf(copy, options);
    final Rect area = copy.boundsOf(scraps);
    final Size drawingSize = _drawingSize(area);
    final Size size = Size(
      drawingSize.width + (2 * _margin),
      drawingSize.height +
          (2 * _margin) +
          (options.hasCaption ? _captionHeight : 0),
    );
    final double pixels = options.size.longestSide / size.longestSide;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder)
      ..scale(pixels)
      ..drawRect(Offset.zero & size, Paint()..color = Colors.white)
      ..save()
      ..translate(_margin, _margin);

    copy.paint(
      canvas,
      drawingSize,
      area: area,
      scraps: scraps,
      hasImages: options.hasImages,
    );
    canvas.restore();

    if (options.hasCaption) {
      _paintCaption(
        canvas,
        Rect.fromLTRB(
          _margin,
          size.height - _captionHeight - (_margin / 2),
          size.width - _margin,
          size.height - (_margin / 2),
        ),
        title: (options.scrapName == null)
            ? title
            : '$title, ${options.scrapName}',
        scale: copy.scaleOf(
          scraps.first,
          unitOf: (TH2FileEditController controller) =>
              MPTextToUser.getLengthUnitTypeAbbreviation(
                controller.scrapLengthUnitType,
              ),
        ),
        pixelsPerPoint: MPDrawingCopy.scaleFor(area, drawingSize),
      );
    }

    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(
      (size.width * pixels).round(),
      (size.height * pixels).round(),
    );

    picture.dispose();

    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );

    image.dispose();

    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Iterable<THScrap> _scrapsOf(
    MPDrawingCopy copy,
    MPPictureOptions options,
  ) {
    final String? name = options.scrapName;
    final THScrap? scrap = (name == null) ? null : copy.scrapNamed(name);

    return (scrap == null) ? copy.scraps : <THScrap>[scrap];
  }

  static Size _drawingSize(Rect area) {
    final double longest = math.max(area.longestSide, 1e-6);
    final double factor = _logicalSide / longest;

    return Size(
      math.max(area.width * factor, _logicalSide * _minSideFactor),
      math.max(area.height * factor, _logicalSide * _minSideFactor),
    );
  }

  static void _paintCaption(
    Canvas canvas,
    Rect area, {
    required String title,
    required ({double lengthUnitsPerPoint, String unit})? scale,
    required double pixelsPerPoint,
  }) {
    const Color color = Color(0xFF202020);
    double titleWidth = area.width;

    if (scale != null) {
      final double unitsPerPixel = scale.lengthUnitsPerPoint / pixelsPerPoint;
      final double length = MPNumericAux.roundNumber(
        area.width * _scaleWidthFactor * unitsPerPixel,
      );
      final double width = length / unitsPerPixel;
      final TextPainter text = _text(
        '${MPNumericAux.roundNumberForScreen(length)} ${scale.unit}',
        area.width / 2,
        color,
      );
      final double right = area.right;
      final double left = right - width;
      final double bottom = area.bottom - 6;

      canvas.drawPath(
        Path()
          ..moveTo(left, bottom - 8)
          ..lineTo(left, bottom)
          ..lineTo(right, bottom)
          ..lineTo(right, bottom - 8),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      text.paint(
        canvas,
        Offset(
          math.min(left + ((width - text.width) / 2), right - text.width),
          bottom - 10 - text.height,
        ),
      );
      titleWidth = area.width - math.max(width, text.width) - 24;
      text.dispose();
    }

    final TextPainter name = _text(title, math.max(titleWidth, 0), color);

    name
      ..paint(canvas, Offset(area.left, area.bottom - name.height))
      ..dispose();
  }

  static TextPainter _text(String text, double maxWidth, Color color) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: color, fontSize: 20),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);
}
