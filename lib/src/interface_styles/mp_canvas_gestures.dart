// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:mapiah/src/auxiliary/mp_interaction_aux.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';

/// Where the events that are for the tool in use go.
class MPCanvasPointerTarget {
  final void Function(PointerDownEvent event) down;
  final void Function(PointerMoveEvent event) move;
  final void Function(PointerUpEvent event) up;
  final void Function(PointerCancelEvent event) cancel;

  const MPCanvasPointerTarget({
    required this.down,
    required this.move,
    required this.up,
    required this.cancel,
  });
}

enum _MPGestureMode {
  none,

  /// A finger is down, but a second one may still follow.
  pending,

  /// The tool has the pointer.
  tool,
  pan,
  pinch,

  /// A pinch that lost a finger: nothing until all are up.
  finished,
}

/// Decides, in every style but the classic one, what a pointer on the drawing
/// is for: the tool in use, moving the page or zooming it.
///
/// * One finger uses the tool; two move and zoom the page around the point
///   between them. The first finger waits [_decisionTime] for the second, so
///   a pinch never leaves a stray point behind.
/// * Once a pen touched the screen, fingers only move the page.
/// * With the space bar held, any tool moves the page until it is released:
///   a mode held by the other hand is the fastest to switch and the hardest
///   to forget (Li, Hinckley, Guan and Landay, CHI 2005).
/// * The wheel zooms around the pointer, also with something selected.
class MPCanvasGestures {
  static const Duration _decisionTime = Duration(milliseconds: 90);
  static const Duration _strokeCanBecomePinchTime = Duration(milliseconds: 300);
  static const double _moveThreshold = 8;
  static const double _wheelZoomPerPixel = 0.0016;
  static const double minCanvasScale = 0.01;
  static const double maxCanvasScale = 200;

  /// Takes the right mouse button from the drawing, in the radial style.
  /// Returns whether it did.
  bool Function(PointerEvent event)? get _secondaryButtonHandler =>
      secondaryButtonHandlers[controller];

  static final Expando<bool Function(PointerEvent event)>
  secondaryButtonHandlers = Expando<bool Function(PointerEvent event)>();

  final TH2FileEditController controller;
  final MPCanvasPointerTarget target;

  final Map<int, Offset> _touches = <int, Offset>{};
  _MPGestureMode _mode = _MPGestureMode.none;
  int? _pointer;
  PointerDownEvent? _pendingDown;
  Timer? _pendingTimer;
  Duration _downTime = Duration.zero;
  double _movedDistance = 0;

  MPCanvasGestures({required this.controller, required this.target});

  void dispose() => _pendingTimer?.cancel();

  void down(PointerDownEvent event) {
    MPInterfaceStyles.isTouch = event.kind != PointerDeviceKind.mouse;

    if ((event.buttons == kSecondaryButton) &&
        (_secondaryButtonHandler?.call(event) ?? false)) {
      return;
    }

    if (event.kind != PointerDeviceKind.touch) {
      if (event.kind == PointerDeviceKind.stylus) {
        MPInterfaceStyles.isFingerDrawing = false;
        _abandonFingers();
      }

      if ((event.buttons == kPrimaryButton) && _isSpaceHeld) {
        _mode = _MPGestureMode.pan;
        _pointer = event.pointer;
        _pendingDown = null;

        return;
      }

      _mode = _MPGestureMode.tool;
      _pointer = event.pointer;
      target.down(event);

      return;
    }

    _touches[event.pointer] = event.localPosition;

    switch (_mode) {
      case _MPGestureMode.none:
        _pointer = event.pointer;
        _pendingDown = event;
        _downTime = event.timeStamp;
        _movedDistance = 0;

        if (MPInterfaceStyles.isFingerDrawing) {
          _mode = _MPGestureMode.pending;
          _pendingTimer = Timer(_decisionTime, _startTool);
        } else {
          _mode = _MPGestureMode.pan;
        }
      case _MPGestureMode.pending || _MPGestureMode.pan:
        _pendingTimer?.cancel();
        _pendingDown = null;
        _mode = _MPGestureMode.pinch;
      case _MPGestureMode.tool:

        /// The start of a stroke turns into a pinch; later, another finger
        /// is the side of the hand.
        if ((controller.freehandLineCreationController.isCapturing ||
                controller.scatterBrush.isPainting) &&
            ((event.timeStamp - _downTime) < _strokeCanBecomePinchTime)) {
          target.cancel(PointerCancelEvent(pointer: _pointer!));
          _mode = _MPGestureMode.pinch;
        }
      case _MPGestureMode.pinch || _MPGestureMode.finished:
        break;
    }
  }

  void move(PointerMoveEvent event) {
    if ((event.buttons == kSecondaryButton) &&
        (_secondaryButtonHandler?.call(event) ?? false)) {
      return;
    }

    switch (_mode) {
      case _MPGestureMode.pending when event.pointer == _pointer:
        final Offset start = _pendingDown!.localPosition;

        _touches[event.pointer] = event.localPosition;

        if ((event.localPosition - start).distance > _moveThreshold) {
          _startTool();
          target.move(event);
        }
      case _MPGestureMode.tool when event.pointer == _pointer:
        target.move(event);
      case _MPGestureMode.pan when event.pointer == _pointer:
        _touches[event.pointer] = event.localPosition;
        _movedDistance += event.localDelta.distance;
        controller.moveCanvasByScreenDelta(event.localDelta);
      case _MPGestureMode.pinch when _touches.containsKey(event.pointer):
        _pinchMove(event);
      case _MPGestureMode.none:
        target.move(event);
      default:
        break;
    }
  }

  void up(PointerUpEvent event) {
    if (_secondaryButtonHandler?.call(event) ?? false) {
      return;
    }

    _touches.remove(event.pointer);

    final _MPGestureMode mode = _mode;

    if ((mode == _MPGestureMode.pinch) || (mode == _MPGestureMode.finished)) {
      _mode = _touches.isEmpty ? _MPGestureMode.none : _MPGestureMode.finished;

      return;
    }

    if ((mode != _MPGestureMode.none) && (event.pointer != _pointer)) {
      return;
    }

    switch (mode) {
      case _MPGestureMode.pending:
        _startTool();
        target.up(event);
      case _MPGestureMode.pan:
        final PointerDownEvent? start = _pendingDown;

        /// A tap still selects while fingers only move the page.
        if ((start != null) &&
            (_movedDistance < _moveThreshold) &&
            controller.isSelectMode) {
          target
            ..down(start)
            ..up(event);
        }
      default:
        target.up(event);
    }

    _pendingDown = null;
    _mode = _touches.isEmpty ? _MPGestureMode.none : _MPGestureMode.finished;
  }

  void cancel(PointerCancelEvent event) {
    _touches.remove(event.pointer);
    if ((_mode == _MPGestureMode.tool) && (event.pointer == _pointer)) {
      target.cancel(event);
    }
    _pendingTimer?.cancel();
    _pendingDown = null;
    _mode = _touches.isEmpty ? _MPGestureMode.none : _MPGestureMode.finished;
  }

  /// Zooms with the wheel. Returns false when the event is for the classic
  /// handling: a trackpad's or one with a modifier, which moves the page.
  bool scroll(PointerScrollEvent event) {
    if ((event.kind == PointerDeviceKind.trackpad) ||
        MPInteractionAux.isShiftPressed() ||
        MPInteractionAux.isMainModifierPressed()) {
      return false;
    }

    zoomAround(
      from: event.localPosition,
      to: event.localPosition,
      factor: math.exp(
        -event.scrollDelta.dy.clamp(-240, 240) * _wheelZoomPerPixel,
      ),
    );

    return true;
  }

  /// Zooms by [factor], with what is at [from] on the screen going to [to].
  void zoomAround({
    required Offset from,
    required Offset to,
    required double factor,
  }) {
    final Offset fixed = controller.offsetScreenToCanvas(from);
    final double scale = (controller.canvasScale * factor).clamp(
      minCanvasScale,
      maxCanvasScale,
    );
    final Offset middle = controller.screenSize.center(Offset.zero);

    /// The drawing's Y goes up, the screen's down.
    controller.setCanvasView(
      center: Offset(
        fixed.dx - ((to.dx - middle.dx) / scale),
        fixed.dy + ((to.dy - middle.dy) / scale),
      ),
      scale: scale,
    );
  }

  bool get _isSpaceHeld => HardwareKeyboard.instance.logicalKeysPressed
      .contains(LogicalKeyboardKey.space);

  void _startTool() {
    final PointerDownEvent? start = _pendingDown;

    _pendingTimer?.cancel();
    if ((_mode != _MPGestureMode.pending) || (start == null)) {
      return;
    }
    _mode = _MPGestureMode.tool;
    _pendingDown = null;
    target.down(start);
  }

  void _abandonFingers() {
    _pendingTimer?.cancel();
    _pendingDown = null;
    _touches.clear();
  }

  void _pinchMove(PointerMoveEvent event) {
    if (_touches.length < 2) {
      return;
    }

    final (Offset, Offset) before = _firstTwoTouches;

    _touches[event.pointer] = event.localPosition;

    final (Offset, Offset) after = _firstTwoTouches;
    final double distanceBefore = (before.$1 - before.$2).distance;

    zoomAround(
      from: (before.$1 + before.$2) / 2,
      to: (after.$1 + after.$2) / 2,
      factor: (distanceBefore < 1)
          ? 1
          : ((after.$1 - after.$2).distance / distanceBefore),
    );
  }

  (Offset, Offset) get _firstTwoTouches {
    final Iterator<Offset> touches = _touches.values.iterator..moveNext();
    final Offset first = touches.current;

    touches.moveNext();

    return (first, touches.current);
  }
}
