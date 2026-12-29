// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_command_option_aux.dart';
import 'package:mapiah/src/auxiliary/mp_element_edit_aux.dart';
import 'package:mapiah/src/auxiliary/mp_freehand_line_aux.dart';
import 'package:mapiah/src/commands/factories/mp_command_factory.dart';
import 'package:mapiah/src/commands/mp_command.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/mp_undo_redo_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/command_options/th_command_option.dart';
import 'package:mapiah/src/elements/parts/th_position_part.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/quick_drawing/mp_line_finish.dart';
import 'package:mapiah/src/quick_drawing/mp_stroke_tidy_aux.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobx/mobx.dart';

part 'th2_file_edit_freehand_line_creation_controller.g.dart';

class TH2FileEditFreehandLineCreationController = TH2FileEditFreehandLineCreationControllerBase
    with _$TH2FileEditFreehandLineCreationController;

/// Captures an in-memory freehand pointer stroke and, on success, commits it
/// as one complete, undoable [THLine], tidied as [MPLineFinish] says. Kept
/// separate from [TH2FileEditAreaLineCreationController] (which edits the file model incrementally for the click-based line tool)
/// because freehand capture must stay transient until pointer-up.
abstract class TH2FileEditFreehandLineCreationControllerBase with Store {
  final TH2FileEditController _th2FileEditController;

  TH2FileEditController get th2FileEditController => _th2FileEditController;

  TH2FileEditFreehandLineCreationControllerBase(this._th2FileEditController);

  @readonly
  bool _isCapturing = false;

  @readonly
  ObservableList<Offset> _sampledCanvasPoints = ObservableList<Offset>();

  @readonly
  Rect? _rawStrokeBoundingBox;

  @readonly
  double _activeSampleSpacingOnScreen = mpFreehandMinimumSampleSpacingOnScreen;

  /// The stroke of the last line, to finish it in another way while nothing
  /// else changed the drawing.
  _MPFinishedStroke? _lastStroke;

  Offset? _firstScreenPosition;

  Offset? _lastAcceptedScreenPosition;

  /// Starts a new stroke at [screenPosition], snapped like an ordinary new
  /// line start point. Abandons any previously unfinished stroke first.
  @action
  void startStroke(Offset screenPosition) {
    if (_isCapturing) {
      abandonStroke();
    }

    final Offset canvasPosition = _snapedCanvasPositionFromScreenPosition(
      screenPosition,
    );

    _isCapturing = true;
    _activeSampleSpacingOnScreen = mpFreehandMinimumSampleSpacingOnScreen;
    _firstScreenPosition = screenPosition;
    _lastAcceptedScreenPosition = screenPosition;
    _sampledCanvasPoints.clear();
    _sampledCanvasPoints.add(canvasPosition);
    _rawStrokeBoundingBox = Rect.fromPoints(canvasPosition, canvasPosition);

    _th2FileEditController.triggerFreehandLineRedraw();
  }

  /// Appends [screenPosition] as a new sample when it is at least
  /// [_activeSampleSpacingOnScreen] logical pixels away from the last
  /// accepted sample. Does nothing while no stroke is being captured.
  @action
  void appendStrokeSample(Offset screenPosition) {
    if (!_isCapturing) {
      return;
    }

    if (!MPFreehandLineAux.isSampleFarEnough(
      candidateScreenPosition: screenPosition,
      lastAcceptedScreenPosition: _lastAcceptedScreenPosition!,
      sampleSpacingOnScreen: _activeSampleSpacingOnScreen,
    )) {
      return;
    }

    _acceptSample(screenPosition, snap: false);

    if (_sampledCanvasPoints.length >= mpFreehandMaximumSampleCount) {
      _compactSampleBuffer();
    }

    _th2FileEditController.triggerFreehandLineRedraw();
  }

  /// Ends capture at [screenPosition], always retaining it as the snapped
  /// final point, then tidies the stroke and commits one [THLine] in
  /// one undoable [MPAddLineCommand]. A stroke shorter than
  /// [mpFreehandMinimumCommittedStrokeLengthOnScreen] is abandoned instead of
  /// committed. Clears all transient state on every exit path.
  @action
  void finishStroke(Offset screenPosition) {
    if (!_isCapturing) {
      return;
    }

    final Offset firstScreenPosition = _firstScreenPosition!;

    _acceptSample(screenPosition, snap: true);

    if (!MPFreehandLineAux.meetsMinimumCommittedStrokeLength(
      firstScreenPosition: firstScreenPosition,
      lastScreenPosition: screenPosition,
    )) {
      abandonStroke();

      return;
    }

    try {
      _addLine(
        _MPFinishedStroke(
          canvasPoints: List<Offset>.of(_sampledCanvasPoints),
          boundingBox: _rawStrokeBoundingBox!,
          pixel: _th2FileEditController.scaleScreenToCanvas(1),
          typeSubtype: _th2FileEditController.elementEditController
              .getLineTypeAndSubtypeForNewLine(),
          scrapMPID: _th2FileEditController.activeScrapID,
          positionInScrap: _th2FileEditController.elementEditController
              .newElementPositionInActiveScrap(),
        ),
        replacesLast: false,
      );
    } catch (error, stackTrace) {
      mpLocator.mpLog.e(
        'TH2FileEditFreehandLineCreationController.finishStroke() failed '
        'to commit the captured stroke.',
        error: error,
        stackTrace: stackTrace,
      );

      rethrow;
    } finally {
      _clearStrokeState();
    }
  }

  /// From now on lines are finished as [finish] says, and so is the one that
  /// was just drawn: until something else changes, it is the one to see the
  /// difference on. It stays one undo step.
  @action
  void finishAs(MPLineFinish finish) {
    if (finish == MPLineFinish.current) {
      return;
    }

    MPLineFinish.current = finish;

    final _MPFinishedStroke? stroke = _lastStroke;
    final MPUndoRedoController undoRedo =
        _th2FileEditController.undoRedoController;

    if ((stroke == null) ||
        _isCapturing ||
        undoRedo.hasRedo ||
        !undoRedo.hasUndo ||
        !_th2FileEditController.isModelMutationAllowed ||
        (undoRedo.currentState != stroke.state) ||
        (_th2FileEditController.activeScrapID != stroke.scrapMPID)) {
      return;
    }

    _addLine(stroke, replacesLast: true);
  }

  void _addLine(_MPFinishedStroke stroke, {required bool replacesLast}) {
    final MPPLATypeSubtype typeSubtype = stroke.typeSubtype;
    final THLine newLine = THLine.fromString(
      parentMPID: stroke.scrapMPID,
      lineTypeString: typeSubtype.type,
    );
    final MPLineFinish finish = MPLineFinish.current;
    final List<THLineSegment>? lineSegments = (finish == MPLineFinish.asDrawn)
        ? MPFreehandLineAux.simplifyStrokeToStraightLineSegments(
            rawCanvasPoints: List<Offset>.of(stroke.canvasPoints),
            rawBoundingBox: stroke.boundingBox,
            lineMPID: newLine.mpID,
            decimalPositions: _th2FileEditController.currentDecimalPositions,
          )
        : MPStrokeTidyAux.tidy(
            canvasPoints: List<Offset>.of(stroke.canvasPoints),
            finish: finish,
            pixel: stroke.pixel,
            lineMPID: newLine.mpID,
            decimalPositions: _th2FileEditController.currentDecimalPositions,
          );

    if (lineSegments == null) {
      return;
    }

    final THLineSegment? closingLineSegment = _closingLineSegment(
      line: newLine,
      typeString: typeSubtype.type,
      lineSegments: lineSegments,
    );
    final List<THElement> lineChildren = [
      ...lineSegments,
      ?closingLineSegment,
      THEndline(parentMPID: newLine.mpID),
    ];
    final MPAddLineCommand addLineCommand =
        MPCommandFactory.addLineFromLineChildren(
          line: newLine,
          typeSubtype: typeSubtype,
          lineChildren: lineChildren,
          th2FileEditController: _th2FileEditController,
          linePositionInParent: stroke.positionInScrap,
        );

    if (replacesLast) {
      _th2FileEditController.executeSubstitutingLastUndo(addLineCommand);
      _th2FileEditController.elementEditController
        ..updateControllersAfterElementEditPartial()
        ..updateControllersAfterElementEditFinal();
    } else {
      _th2FileEditController.execute(addLineCommand);
    }
    _th2FileEditController.elementEditController.setInsertionAnchor(
      newLine.mpID,
    );

    _lastStroke = stroke
      ..state = _th2FileEditController.undoRedoController.currentState;
  }

  /// The line segment that closes the new [line], or null if the default
  /// options don't give it `-close on` or it is already closed.
  THLineSegment? _closingLineSegment({
    required THLine line,
    required String typeString,
    required List<THLineSegment> lineSegments,
  }) {
    final List<THCommandOption> defaultOptions = _th2FileEditController
        .defaultOptionsController
        .getApplicableDefaults(
          elementType: THElementType.line,
          typeString: typeString,
        );

    if (!MPCommandOptionAux.hasCloseOn(defaultOptions)) {
      return null;
    }

    return MPElementEditAux.createClosingLineSegment(
      lineMPID: line.mpID,
      lineSegments: lineSegments,
    );
  }

  /// Discards the in-memory stroke without touching the file or the undo
  /// queue. Safe to call when no stroke is being captured.
  @action
  void abandonStroke() {
    _clearStrokeState();
  }

  void _acceptSample(Offset screenPosition, {required bool snap}) {
    final Offset canvasPosition = snap
        ? _snapedCanvasPositionFromScreenPosition(screenPosition)
        : _th2FileEditController.offsetScreenToCanvas(screenPosition);

    _sampledCanvasPoints.add(canvasPosition);
    _rawStrokeBoundingBox = _rawStrokeBoundingBox!.expandToInclude(
      Rect.fromPoints(canvasPosition, canvasPosition),
    );
    _lastAcceptedScreenPosition = screenPosition;
  }

  void _compactSampleBuffer() {
    final List<Offset> compacted = MPFreehandLineAux.compactSampleBuffer(
      List<Offset>.of(_sampledCanvasPoints),
    );

    _sampledCanvasPoints
      ..clear()
      ..addAll(compacted);
    _activeSampleSpacingOnScreen *= 2;
  }

  void _clearStrokeState() {
    _isCapturing = false;
    _sampledCanvasPoints.clear();
    _rawStrokeBoundingBox = null;
    _activeSampleSpacingOnScreen = mpFreehandMinimumSampleSpacingOnScreen;
    _firstScreenPosition = null;
    _lastAcceptedScreenPosition = null;

    _th2FileEditController.triggerFreehandLineRedraw();
  }

  Offset _snapedCanvasPositionFromScreenPosition(Offset screenPosition) {
    final THPositionPart? snapedPosition = _th2FileEditController.snapController
        .getCanvasSnapedPositionFromScreenOffset(screenPosition);

    return snapedPosition?.coordinates ??
        _th2FileEditController.offsetScreenToCanvas(screenPosition);
  }
}

/// What a line was made of.
class _MPFinishedStroke {
  final List<Offset> canvasPoints;
  final Rect boundingBox;

  /// The size of a logical pixel on the drawing, when it was drawn.
  final double pixel;
  final MPPLATypeSubtype typeSubtype;
  final int scrapMPID;
  final int positionInScrap;

  /// The one of the drawing once it had the line: see
  /// [MPUndoRedoController.currentState].
  int state = -1;

  _MPFinishedStroke({
    required this.canvasPoints,
    required this.boundingBox,
    required this.pixel,
    required this.typeSubtype,
    required this.scrapMPID,
    required this.positionInScrap,
  });
}
