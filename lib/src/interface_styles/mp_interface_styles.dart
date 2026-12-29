// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobx/mobx.dart';

/// The arrangements of Mapiah's window. [classic] is the original one.
enum MPInterfaceStyle {
  classic(Icons.widgets_outlined),
  workbench(Icons.view_sidebar_outlined),
  sketchbook(Icons.draw_outlined),

  /// Set aside for now: it works, but it is not in the list to choose from.
  radial(Icons.radar, isOffered: false);

  final IconData icon;
  final bool isOffered;

  const MPInterfaceStyle(this.icon, {this.isOffered = true});

  /// The ones to choose from.
  static final List<MPInterfaceStyle> offered = values
      .where((MPInterfaceStyle style) => style.isOffered)
      .toList();

  String get label {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return switch (this) {
      classic => texts.interfaceStyleNameClassic,
      workbench => texts.interfaceStyleNameWorkbench,
      sketchbook => texts.interfaceStyleNameSketchbook,
      radial => texts.interfaceStyleNameRadial,
    };
  }

  String get description {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return switch (this) {
      classic => texts.interfaceStyleDescriptionClassic,
      workbench => texts.interfaceStyleDescriptionWorkbench,
      sketchbook => texts.interfaceStyleDescriptionSketchbook,
      radial => texts.interfaceStyleDescriptionRadial,
    };
  }

  bool get isClassic => this == MPInterfaceStyle.classic;
}

/// The choice of [MPInterfaceStyle] and what goes with it. Reading any of
/// these inside an `Observer` rebuilds it when they change.
class MPInterfaceStyles {
  static const double minScale = 0.8;
  static const double maxScale = 2;

  /// The view starts as the finished map: no line points over the symbols.
  static final Observable<bool> _isFinishedLook = Observable<bool>(true);
  static final Observable<bool> _isLoupeOn = Observable<bool>(false);

  /// Whether a finger draws. Turned off by the first touch of a pen, so the
  /// hand that holds it can rest on the screen and only move the page.
  static final Observable<bool> _isFingerDrawing = Observable<bool>(true);

  /// Whether the last pointer was a finger or a pen, which need bigger
  /// targets than a mouse.
  static final Observable<bool> _isTouch = Observable<bool>(
    (defaultTargetPlatform == TargetPlatform.android) ||
        (defaultTargetPlatform == TargetPlatform.iOS),
  );

  static MPInterfaceStyle get current {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.Internal_InterfaceStyle,
    );

    final String name = mpLocator.mpSettingsController.getStringWithDefault(
      MPSettingID.Internal_InterfaceStyle,
    );

    return MPInterfaceStyle.values.firstWhere(
      (MPInterfaceStyle style) => style.name == name,
      orElse: () => MPInterfaceStyle.classic,
    );
  }

  static set current(MPInterfaceStyle style) {
    mpLocator.mpSettingsController.setString(
      MPSettingID.Internal_InterfaceStyle,
      style.name,
    );
    mpLocator.mpGeneralController.triggerAllOpenTH2FilesRedraw();
  }

  static bool get isClassic => current.isClassic;

  static bool get isLeftHanded {
    mpLocator.mpSettingsController.getTrigger(MPSettingID.Internal_LeftHanded);

    return mpLocator.mpSettingsController.getBoolWithDefault(
      MPSettingID.Internal_LeftHanded,
    );
  }

  static set isLeftHanded(bool value) => mpLocator.mpSettingsController.setBool(
    MPSettingID.Internal_LeftHanded,
    value,
  );

  /// The size the user chose, over the one [MPStyleMetrics] works out.
  static double get userScale {
    mpLocator.mpSettingsController.getTrigger(
      MPSettingID.Internal_InterfaceScale,
    );

    final double value = mpLocator.mpSettingsController.getDoubleWithDefault(
      MPSettingID.Internal_InterfaceScale,
    );

    return (value.isFinite && (value > 0))
        ? value.clamp(minScale, maxScale)
        : 1;
  }

  static set userScale(double value) =>
      mpLocator.mpSettingsController.setDouble(
        MPSettingID.Internal_InterfaceScale,
        value.clamp(minScale, maxScale),
      );

  static bool get isFinishedLook => _isFinishedLook.value;

  static set isFinishedLook(bool value) {
    runInAction(() => _isFinishedLook.value = value);
    mpLocator.mpGeneralController.triggerAllOpenTH2FilesRedraw();
  }

  static bool get isLoupeOn => _isLoupeOn.value;

  static set isLoupeOn(bool value) =>
      runInAction(() => _isLoupeOn.value = value);

  static bool get isFingerDrawing => _isFingerDrawing.value;

  static set isFingerDrawing(bool value) =>
      runInAction(() => _isFingerDrawing.value = value);

  static bool get isTouch => _isTouch.value;

  static set isTouch(bool value) {
    if (_isTouch.value != value) {
      runInAction(() => _isTouch.value = value);
    }
  }

  /// Whether the points of the lines show, given the user's [setting].
  static bool showLinePoints(bool setting) =>
      setting && (isClassic || !isFinishedLook);
}

/// How much room there is and how big things must be in it.
///
/// Sizes are in logical pixels, which Flutter already scales by the screen's
/// own scaling. [scale] adds to that on a screen left at 100% with a very
/// high resolution, where everything would be tiny.
@immutable
class MPStyleMetrics {
  final Size size;
  final bool isTouch;
  final double scale;

  const MPStyleMetrics({
    required this.size,
    required this.isTouch,
    required this.scale,
  });

  factory MPStyleMetrics.forSize(Size size) => MPStyleMetrics(
    size: size,
    isTouch: MPInterfaceStyles.isTouch,
    scale: scaleFor(size, userScale: MPInterfaceStyles.userScale),
  );

  /// The user's scale over the automatic one, never so big that a phone's
  /// width no longer holds six tools.
  static double scaleFor(Size size, {required double userScale}) {
    final double shortest = size.shortestSide;
    final double automatic = (shortest >= 1900)
        ? 1.5
        : ((shortest >= 1300) ? 1.2 : 1);

    return (automatic * userScale).clamp(
      0.8,
      math.max(1.0, math.min(size.width / 360, 3)),
    );
  }

  double get width => size.width / scale;
  double get height => size.height / scale;

  /// A phone held upright, or a very narrow window.
  bool get isCompact => width < 600;

  /// A tablet, or half of a laptop's screen.
  bool get isMedium => !isCompact && (width < 1000);
  bool get isExpanded => width >= 1000;

  /// A phone held sideways: tools go beside the drawing, not under it.
  bool get isShort => height < 480;

  /// The tools used all the time. On touch, 58 logical pixels are 9.2 mm,
  /// the size Parhi, Karlson and Bederson (2006) found enough for a thumb.
  double get tool => (isTouch ? 58 : 40) * scale;

  /// Everything else that is pressed.
  double get button => (isTouch ? 48 : 36) * scale;
  double get icon => (isTouch ? 26 : 22) * scale;
  double get smallText => 12 * scale;
  double get text => 14 * scale;
  double get gap => 8 * scale;
}
