// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:ui';

import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/measuring/mp_scrap_ruler.dart';
import 'package:mobx/mobx.dart';

/// What the measuring tool measures on a drawing. It never changes the file.
class MPMeasureController {
  final TH2FileEditController th2FileEditController;

  /// The places measured, one after the other, on the canvas.
  final ObservableList<Offset> points = ObservableList<Offset>();

  /// Whether the last point follows the pointer.
  bool _isDragging = false;

  MPMeasureController({required this.th2FileEditController});

  /// The ruler of the active scrap, or null without one. Observable.
  MPScrapRuler? get ruler {
    /// Read for MobX: the scale of the scrap can change.
    th2FileEditController.modelRevision;

    final THElement? scrap = th2FileEditController.th2File.tryElementByMPID(
      th2FileEditController.activeScrapID,
    );

    return (scrap is THScrap) ? MPScrapRuler.of(scrap) : null;
  }

  /// Those between each two points. Observable.
  List<MPScrapMeasurement> get measurements {
    final MPScrapRuler? ruler = this.ruler;

    return (ruler == null)
        ? const <MPScrapMeasurement>[]
        : <MPScrapMeasurement>[
            for (int i = 1; i < points.length; i++)
              ruler.measure(points[i - 1], points[i]),
          ];
  }

  void clear() => runInAction(() {
    _isDragging = false;
    points.clear();
  });

  /// A tap: the start of a measurement or its next place.
  void addPoint(Offset screenPosition) =>
      runInAction(() => points.add(_canvasPosition(screenPosition)));

  /// A drag measures anew, except from the last place, where it goes on.
  void startDrag(Offset screenPosition) => runInAction(() {
    final bool goesOn =
        points.isNotEmpty &&
        ((th2FileEditController.offsetCanvasToScreen(points.last) -
                    screenPosition)
                .distance <=
            mpMeasureContinueDistanceOnScreen);

    if (!goesOn) {
      points
        ..clear()
        ..add(_canvasPosition(screenPosition));
    }
    points.add(points.last);
    _isDragging = true;
  });

  void updateDrag(Offset screenPosition) {
    if (_isDragging) {
      runInAction(() => points.last = _canvasPosition(screenPosition));
    }
  }

  void endDrag(Offset screenPosition) {
    updateDrag(screenPosition);
    _isDragging = false;
  }

  void cancelDrag() {
    if (_isDragging) {
      clear();
    }
  }

  Offset _canvasPosition(Offset screenPosition) {
    final THPositionPart? snapped = th2FileEditController.snapController
        .getCanvasSnapedPositionFromScreenOffset(screenPosition);

    return snapped?.coordinates ??
        th2FileEditController.offsetScreenToCanvas(screenPosition);
  }
}
