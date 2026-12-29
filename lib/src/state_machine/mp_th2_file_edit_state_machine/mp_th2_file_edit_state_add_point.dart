// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
part of 'mp_th2_file_edit_state.dart';

class MPTH2FileEditStateAddPoint extends MPTH2FileEditState
    with
        MPTH2FileEditPageAltClickMixin,
        MPTH2FileEditStateMoveCanvasMixin,
        MPTH2FileEditStateKeyDownMixin {
  MPTH2FileEditStateAddPoint({required super.th2FileEditController});

  @override
  void setCursor() {
    th2FileEditController.setCanvasCursor(SystemMouseCursors.precise);
  }

  @override
  void onStateEnter(MPTH2FileEditState previousState) {
    final MPPLATypeSubtype pointTypeSubtype = elementEditController
        .getPointTypeAndSubtypeForNewPoint();

    th2FileEditController.setStatusBarMessage(
      mpLocator.appLocalizations.th2FileEditPageAddPointStatusBarMessage(
        pointTypeSubtype.typeSubtypeID,
      ),
    );
  }

  @override
  void onStateExit(MPTH2FileEditState nextState) {
    th2FileEditController.scatterBrush.abandonStroke();
    th2FileEditController.setStatusBarMessage('');
  }

  /// Alt+click keeps choosing a scrap with the brush on.
  @override
  void onPrimaryButtonPointerDown(PointerDownEvent event) {
    if (th2FileEditController.scatterBrush.isInUse &&
        !MPInteractionAux.isAltPressed()) {
      th2FileEditController.scatterBrush.startStroke(event.localPosition);
    }
  }

  @override
  void onPrimaryButtonDragUpdate(PointerMoveEvent event) {
    th2FileEditController.scatterBrush.continueStroke(event.localPosition);
  }

  @override
  void onPrimaryButtonDragEnd(PointerUpEvent event) {
    th2FileEditController.scatterBrush.finishStroke(event.localPosition);
  }

  @override
  void onPrimaryButtonPointerCancel(PointerCancelEvent event) {
    th2FileEditController.scatterBrush.abandonStroke();
  }

  @override
  bool onKeyDownEvent(KeyDownEvent event) {
    if ((event.logicalKey == LogicalKeyboardKey.escape) &&
        !MPInteractionAux.isAnyModifierPressed() &&
        th2FileEditController.scatterBrush.isPainting) {
      th2FileEditController.scatterBrush.abandonStroke();

      return true;
    }

    return performCommandOfKeys(event);
  }

  @override
  Future<void> onPrimaryButtonClick(PointerUpEvent event) async {
    if (th2FileEditController.scatterBrush.isPainting) {
      th2FileEditController.scatterBrush.finishStroke(event.localPosition);

      return Future.value();
    }

    if (onAltPrimaryButtonClick(event)) {
      return Future.value();
    }

    final MPPLATypeSubtype typeSubtype = elementEditController
        .getPointTypeAndSubtypeForNewPoint();
    final Offset snapedScreenOffset = snapController
        .getScreenSnapedOffsetFromScreenOffset(event.localPosition);

    elementEditController.addPoint(
      newPointScreenPosition: snapedScreenOffset,
      pointTypeString: typeSubtype.type,
      pointSubtypeString: typeSubtype.subtype,
    );

    return Future.value();
  }

  @override
  void onSelectAll() {
    selectionController.selectAllElements();
  }

  @override
  MPTH2FileEditStateType get type => MPTH2FileEditStateType.addPoint;
}
