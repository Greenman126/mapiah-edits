// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_drawing_copy.dart';
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/drawing_comparison/mp_comparison_painter.dart';
import 'package:mapiah/src/drawing_comparison/mp_drawing_comparison.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Two versions of a drawing, beside each other or one over the other, with
/// what is different between them, one difference after the other.
class MPComparisonPage extends StatefulWidget {
  /// Used only for the folder that the paths of the images start in.
  final String filename;
  final Uint8List before;
  final Uint8List after;

  /// How the user knows the earlier version: a file name, or when it was.
  final String beforeName;

  const MPComparisonPage({
    required this.filename,
    required this.before,
    required this.after,
    required this.beforeName,
    super.key,
  });

  @override
  State<MPComparisonPage> createState() => _MPComparisonPageState();
}

/// All that the page needs, once both versions are read.
class _MPComparison {
  final ui.Picture before;
  final ui.Picture after;
  final List<MPDrawingDifference> differences;
  final MPComparisonView view;

  const _MPComparison({
    required this.before,
    required this.after,
    required this.differences,
    required this.view,
  });

  void dispose() {
    before.dispose();
    after.dispose();
    view.dispose();
  }
}

class _MPComparisonPageState extends State<MPComparisonPage> {
  static const double _touchSize = 48;

  /// The drawings are painted once, as on a screen of this size.
  static const double _paintedSide = 1000;

  _MPComparison? _comparison;
  bool _hasFailed = false;
  bool _isOverlay = false;

  /// The kinds of differences the user took out.
  final Set<MPDifferenceKind> _hidden = <MPDifferenceKind>{};
  List<MPDrawingDifference> _shown = const <MPDrawingDifference>[];
  int? _focusedIndex;

  /// The zoom when the last update of the gesture came.
  double _gestureScale = 1;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    _comparison?.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    _MPComparison? comparison;

    try {
      comparison = await _compare();
    } on Object catch (error, stackTrace) {
      mpLocator.mpLog.e(
        'Failed to compare the drawings',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (!mounted) {
      comparison?.dispose();

      return;
    }

    setState(() {
      _comparison = comparison;
      _hasFailed = comparison == null;
      _shown = comparison?.differences ?? const <MPDrawingDifference>[];
    });
  }

  Future<_MPComparison?> _compare() async {
    final MPDrawingCopy? before = await MPDrawingCopy.read(
      filename: widget.filename,
      bytes: widget.before,
    );
    final MPDrawingCopy? after = await MPDrawingCopy.read(
      filename: widget.filename,
      bytes: widget.after,
    );

    try {
      if ((before == null) || (after == null)) {
        return null;
      }

      final List<Rect> bounds = <Rect>[
        for (final MPDrawingCopy copy in <MPDrawingCopy>[before, after])
          if (copy.scraps.isNotEmpty) copy.boundsOf(copy.scraps),
      ];

      if (bounds.isEmpty) {
        return null;
      }

      final Rect area = bounds.reduce((Rect a, Rect b) => a.expandToInclude(b));

      return _MPComparison(
        before: _pictureOf(before, area),
        after: _pictureOf(after, area),
        differences: MPDrawingComparison.compare(before, after),
        view: MPComparisonView(area),
      );
    } finally {
      before?.dispose();
      after?.dispose();
    }
  }

  /// [copy] in canvas coordinates.
  static ui.Picture _pictureOf(MPDrawingCopy copy, Rect area) {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    const Size size = Size.square(_paintedSide);
    final double scale = MPDrawingCopy.scaleFor(area, size);

    /// Undoes what [MPDrawingCopy.paint] does to get to the screen.
    canvas
      ..translate(area.center.dx, area.center.dy)
      ..scale(1 / scale, -1 / scale)
      ..translate(-size.width / 2, -size.height / 2);
    copy.paint(canvas, size, area: area, scraps: copy.scraps);

    return recorder.endRecording();
  }

  void _toggleKind(MPDifferenceKind kind) {
    final MPDrawingDifference? focused = _focused;

    setState(() {
      _hidden.contains(kind) ? _hidden.remove(kind) : _hidden.add(kind);
      _shown = _comparison!.differences
          .where(
            (MPDrawingDifference difference) =>
                !_hidden.contains(difference.kind),
          )
          .toList();

      final int index = (focused == null) ? -1 : _shown.indexOf(focused);

      _focusedIndex = (index < 0) ? null : index;
    });
  }

  MPDrawingDifference? get _focused {
    final int? index = _focusedIndex;

    return (index == null) ? null : _shown[index];
  }

  void _step(int by) {
    if (_shown.isEmpty) {
      return;
    }

    final int? index = _focusedIndex;

    setState(() {
      _focusedIndex = (index == null)
          ? ((by > 0) ? 0 : (_shown.length - 1))
          : ((index + by) % _shown.length);
    });
    _comparison!.view.show(_focused!.bounds);
  }

  void _showAll() {
    setState(() => _focusedIndex = null);
    _comparison!.view.showAll();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = mpLocator.appLocalizations;
    final _MPComparison? comparison = _comparison;

    return Scaffold(
      appBar: AppBar(
        title: Text(texts.mpCompareTitle),
        actions: <Widget>[
          if (comparison != null)
            IconButton(
              key: const ValueKey<String>('MPComparisonShowAll'),
              constraints: const BoxConstraints.tightFor(
                width: _touchSize,
                height: _touchSize,
              ),
              tooltip: texts.mpCompareShowAll,
              onPressed: _showAll,
              icon: const Icon(Icons.fit_screen_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: (comparison == null)
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _hasFailed
                      ? Text(texts.mpCompareFailed, textAlign: TextAlign.center)
                      : const CircularProgressIndicator(),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: _views(texts, comparison)),
                  _controls(texts, comparison),
                ],
              ),
      ),
    );
  }

  Widget _views(AppLocalizations texts, _MPComparison comparison) {
    final Color line = Theme.of(context).colorScheme.outline;

    if (_isOverlay) {
      return _view(
        comparison,
        MPComparisonSide.both,
        texts.mpCompareOverlayLabel(widget.beforeName),
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth > constraints.maxHeight;

        return Flex(
          direction: isWide ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _view(
                comparison,
                MPComparisonSide.before,
                widget.beforeName,
              ),
            ),
            SizedBox(
              width: isWide ? 2 : null,
              height: isWide ? null : 2,
              child: ColoredBox(color: line),
            ),
            Expanded(
              child: _view(
                comparison,
                MPComparisonSide.after,
                texts.mpCompareNow,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _view(_MPComparison comparison, MPComparisonSide side, String label) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;

        return Listener(
          onPointerSignal: (PointerSignalEvent event) {
            if (event is PointerScrollEvent) {
              comparison.view.zoomBy(
                (event.scrollDelta.dy > 0) ? (1 / 1.15) : 1.15,
                event.localPosition,
                size,
              );
            }
          },
          child: GestureDetector(
            key: ValueKey<MPComparisonSide>(side),
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) => _gestureScale = 1,
            onScaleUpdate: (ScaleUpdateDetails details) {
              comparison.view
                ..moveBy(details.focalPointDelta, size)
                ..zoomBy(
                  details.scale / _gestureScale,
                  details.localFocalPoint,
                  size,
                );
              _gestureScale = details.scale;
            },
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                MPDarkTheme.drawing(
                  child: ColoredBox(
                    color: Colors.white,
                    child: CustomPaint(
                      painter: MPComparisonPainter(
                        picture: (side == MPComparisonSide.before)
                            ? comparison.before
                            : comparison.after,
                        differences: _shown,
                        focused: _focused,
                        side: side,
                        view: comparison.view,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  right: 8,
                  child: IgnorePointer(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: colors.onSurface),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _controls(AppLocalizations texts, _MPComparison comparison) {
    final ThemeData theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                minimumSize: const Size(0, _touchSize),
              ),
              segments: <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: false,
                  label: Text(texts.mpCompareSideBySide),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text(texts.mpCompareOverlay),
                ),
              ],
              selected: <bool>{_isOverlay},
              onSelectionChanged: (Set<bool> isOverlay) =>
                  setState(() => _isOverlay = isOverlay.single),
            ),
            const SizedBox(height: 4),
            if (comparison.differences.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(texts.mpCompareSame),
              )
            else ...<Widget>[
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final MPDifferenceKind kind in MPDifferenceKind.values)
                    _kindChip(texts, comparison, kind),
                ],
              ),
              Row(
                children: <Widget>[
                  _stepButton(texts.mpComparePrevious, Icons.arrow_back, -1),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _focusedText(texts),
                        key: const ValueKey<String>('MPComparisonFocused'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  _stepButton(texts.mpCompareNext, Icons.arrow_forward, 1),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stepButton(String tooltip, IconData icon, int by) =>
      IconButton.filledTonal(
        constraints: const BoxConstraints.tightFor(
          width: 56,
          height: _touchSize,
        ),
        tooltip: tooltip,
        onPressed: _shown.isEmpty ? null : () => _step(by),
        icon: Icon(icon),
      );

  Widget _kindChip(
    AppLocalizations texts,
    _MPComparison comparison,
    MPDifferenceKind kind,
  ) {
    final int count = comparison.differences
        .where((MPDrawingDifference difference) => difference.kind == kind)
        .length;

    return FilterChip(
      key: ValueKey<MPDifferenceKind>(kind),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      showCheckmark: false,
      avatar: Icon(
        _hidden.contains(kind) ? Icons.circle_outlined : Icons.circle,
        color: MPComparisonColors.of(kind),
      ),
      label: Text(switch (kind) {
        MPDifferenceKind.added => texts.mpCompareAdded(count),
        MPDifferenceKind.removed => texts.mpCompareRemoved(count),
        MPDifferenceKind.changed => texts.mpCompareChanged(count),
      }),
      selected: (count > 0) && !_hidden.contains(kind),
      onSelected: (count == 0) ? null : (_) => _toggleKind(kind),
    );
  }

  String _focusedText(AppLocalizations texts) {
    final MPDrawingDifference? focused = _focused;

    if (focused == null) {
      return texts.mpCompareHint;
    }

    final String what = switch (focused.kind) {
      MPDifferenceKind.added => texts.mpCompareWasAdded,
      MPDifferenceKind.removed => texts.mpCompareWasRemoved,
      MPDifferenceKind.changed => <String>[
        if (focused.details.contains(MPChangeDetail.type))
          texts.mpCompareOtherType(focused.before!.name),
        if (focused.details.contains(MPChangeDetail.shape))
          focused.element.isPoint
              ? texts.mpCompareMoved
              : texts.mpCompareReshaped,
        if (focused.details.contains(MPChangeDetail.options))
          texts.mpCompareOtherOptions,
      ].join(', '),
    };

    return texts.mpCompareFocused(
      _focusedIndex! + 1,
      _shown.length,
      focused.element.name,
      what,
    );
  }
}
