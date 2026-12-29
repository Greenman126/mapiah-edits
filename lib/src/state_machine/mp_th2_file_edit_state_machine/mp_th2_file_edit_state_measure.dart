// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
part of 'mp_th2_file_edit_state.dart';

/// Measures distances and directions on the drawing, without changing it.
class MPTH2FileEditStateMeasure extends MPTH2FileEditState
    with MPTH2FileEditStateMoveCanvasMixin, MPTH2FileEditStateKeyDownMixin {
  Offset? _dragStartScreenCoordinates;
  bool _isDragging = false;

  MPTH2FileEditStateMeasure({required super.th2FileEditController});

  MPMeasureController get _measureController =>
      th2FileEditController.measureController;

  @override
  void setCursor() {
    th2FileEditController.setCanvasCursor(SystemMouseCursors.precise);
  }

  @override
  void onStateEnter(MPTH2FileEditState previousState) {
    selectionController.clearSelectedElements();
    selectionController.clearSelectedLineSegments();
  }

  @override
  void onStateExit(MPTH2FileEditState nextState) {
    _measureController.clear();
    th2FileEditController.setStatusBarMessage('');
  }

  @override
  void updateStatusBarMessage() {
    th2FileEditController.setStatusBarMessage(
      mpLocator.appLocalizations.mpMeasureHint,
    );
  }

  @override
  void onPrimaryButtonPointerDown(PointerDownEvent event) {
    _dragStartScreenCoordinates = event.localPosition;
    _isDragging = false;
  }

  @override
  void onPrimaryButtonDragUpdate(PointerMoveEvent event) {
    if (!_isDragging) {
      _isDragging = true;
      _measureController.startDrag(
        _dragStartScreenCoordinates ?? event.localPosition,
      );
    }
    _measureController.updateDrag(event.localPosition);
  }

  @override
  void onPrimaryButtonDragEnd(PointerUpEvent event) {
    _isDragging = false;
    _measureController.endDrag(event.localPosition);
  }

  @override
  Future<void> onPrimaryButtonClick(PointerUpEvent event) {
    _measureController.addPoint(event.localPosition);

    return Future<void>.value();
  }

  @override
  void onPrimaryButtonPointerCancel(PointerCancelEvent event) {
    _isDragging = false;
    _measureController.cancelDrag();
  }

  /// Esc first clears the measurement and then leaves the tool.
  @override
  VoidCallback? commandAction(MPShortcut command) =>
      ((command == MPShortcut.close) && _measureController.points.isNotEmpty)
      ? _measureController.clear
      : super.commandAction(command);

  @override
  void onSelectAll() {
    selectionController.selectAllElements();
  }

  @override
  MPTH2FileEditStateType get type => MPTH2FileEditStateType.measure;
}
