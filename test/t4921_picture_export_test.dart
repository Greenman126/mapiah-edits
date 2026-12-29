// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/generated/i18n/app_localizations_en.dart';
import 'package:mapiah/src/picture_export/mp_picture_export.dart';

import 'th_test_aux.dart';

/// `second` is ten times as wide as `first`, far to its right, so what a
/// picture has can be told from its shape.
const String _drawing =
    'encoding utf-8\n'
    'scrap first -scale [0 0 400 0 0 0 10 0 m]\n'
    'line wall -close on\n'
    '  0 0\n  100 0\n  100 100\n  0 100\n  0 0\nendline\n'
    'point 50 50 stalactite\n'
    'endscrap\n'
    'scrap second -scale [0 0 400 0 0 0 10 0 m]\n'
    'line pit\n  1000 0\n  2000 0\n  2000 100\nendline\n'
    'endscrap\n';

/// The size of [png] and the parts of its width with ink, from 0 to 1.
Future<(int, int, double, double)> _inkOf(
  Uint8List png, {
  required double bottom,
}) async {
  final ui.Codec codec = await ui.instantiateImageCodec(png);
  final ui.Image image = (await codec.getNextFrame()).image;
  final ByteData pixels = (await image.toByteData())!;
  int left = image.width;
  int right = -1;

  for (int y = 0; y < image.height * bottom; y++) {
    for (int x = 0; x < image.width; x++) {
      if (pixels.getUint8((((y * image.width) + x) * 4) + 1) < 128) {
        left = (x < left) ? x : left;
        right = (x > right) ? x : right;
      }
    }
  }

  return (image.width, image.height, left / image.width, right / image.width);
}

void main() {
  THTestAux.ensureTestEnvironment();

  final MPLocator locator = MPLocator();

  setUp(() async {
    locator.appLocalizations = AppLocalizationsEn();
    await locator.mpSettingsController.initialized;
    MPTextToUser.initialize();
  });

  Future<MPDrawingCopy> read(String contents) async =>
      (await MPDrawingCopy.read(
        filename: 'cave.th2',
        bytes: utf8.encode(contents),
      ))!;

  test('all the scraps fill the picture, at the size asked for', () async {
    final MPDrawingCopy copy = await read(_drawing);

    addTearDown(copy.dispose);

    for (final MPPictureSize size in MPPictureSize.values) {
      final (int width, int height, double left, double right) = await _inkOf(
        await MPPictureExport.png(
          copy,
          MPPictureOptions(size: size, hasCaption: false),
          title: 'cave',
        ),
        bottom: 1,
      );

      expect(width, size.longestSide);
      expect(height, lessThan(width));
      expect(left, lessThan(0.05));
      expect(right, greaterThan(0.94));
    }
  });

  test('one scrap alone, with its caption under it', () async {
    final MPDrawingCopy copy = await read(_drawing);

    addTearDown(copy.dispose);

    const MPPictureOptions options = MPPictureOptions(
      size: MPPictureSize.small,
      hasCaption: false,
    );
    final (int width, int height, double left, double right) = await _inkOf(
      await MPPictureExport.png(
        copy,
        options.copyWith(scrapName: () => 'first'),
        title: 'cave',
      ),
      bottom: 1,
    );

    /// A square, as the scrap.
    expect(width, height);
    expect(left, lessThan(0.05));
    expect(right, greaterThan(0.94));

    final (int captionWidth, int captionHeight, _, _) = await _inkOf(
      await MPPictureExport.png(
        copy,
        options.copyWith(scrapName: () => 'first', hasCaption: true),
        title: 'cave',
      ),
      bottom: 1,
    );

    expect(captionHeight, greaterThan(captionWidth));
  });

  test("a drawing that can't be read gives no copy", () async {
    expect(
      await MPDrawingCopy.read(
        filename: 'cave.th2',
        bytes: utf8.encode('encoding utf-8\nscrap a\nline wall\n  0 x\n'),
      ),
      isNull,
    );
  });

  test('a sample cave', () async {
    final String? target = Platform.environment['MAPIAH_PICTURE'];
    final MPDrawingCopy copy = await read(
      File('assets/demo/demo_th2.txt').readAsStringSync(),
    );

    addTearDown(copy.dispose);

    final Uint8List png = await MPPictureExport.png(
      copy,
      const MPPictureOptions(size: MPPictureSize.small),
      title: 'rabbit',
    );

    expect(png.length, greaterThan(20000));

    if (target != null) {
      File(target).writeAsBytesSync(png);
    }
  });
}
