// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_setting_type.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_theme.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobx/mobx.dart';

/// What a step of a guide can be done with: how the drawing was when the step
/// started. Reading it inside a reaction follows its changes.
@immutable
class MPGuideSnapshot {
  final double canvasScale;
  final Offset canvasTranslation;
  final int lines;
  final int points;
  final bool hasRedo;

  const MPGuideSnapshot({
    required this.canvasScale,
    required this.canvasTranslation,
    required this.lines,
    required this.points,
    required this.hasRedo,
  });

  factory MPGuideSnapshot.of(TH2FileEditController controller) {
    controller.modelRevision;

    final Iterable<THElement> elements = controller.isFileLoaded
        ? controller.th2File.elements.values
        : const <THElement>[];

    return MPGuideSnapshot(
      canvasScale: controller.canvasScale,
      canvasTranslation: controller.canvasTranslation,
      lines: elements.whereType<THLine>().length,
      points: elements.whereType<THPoint>().length,
      hasRedo: controller.hasRedo,
    );
  }
}

typedef MPGuideStepTest = bool Function(
  TH2FileEditController controller,
  MPGuideSnapshot before,
  MPGuideSnapshot now,
);

@immutable
class MPGuideStep {
  final String title;
  final String text;

  /// The [MPStyleCommand.id] of the button to press, which gets a ring.
  final String? Function(TH2FileEditController controller)? highlight;

  /// Whether the user did what the step asks for, which takes the guide to the
  /// next one. A step without it waits for the button.
  final MPGuideStepTest? isDone;

  /// Prepares the drawing for the step.
  final void Function(TH2FileEditController controller)? onStart;

  const MPGuideStep({
    required this.title,
    required this.text,
    this.highlight,
    this.isDone,
    this.onStart,
  });
}

/// Steps shown over the drawing, one by one, while everything keeps working:
/// the user learns by doing each thing in the real program.
@immutable
class MPGuide {
  final String title;

  /// In the language in use, which can change while the guide shows.
  final List<MPGuideStep> Function({required bool isTouch}) steps;

  /// Whether the steps can be taken in any order, from a list.
  final bool hasContents;

  /// Whether closing it leaves a button that opens it again.
  final bool isKept;

  const MPGuide({
    required this.title,
    required this.steps,
    this.hasContents = false,
    this.isKept = false,
  });

  /// The first minutes with the program.
  static MPGuide tutorial() => MPGuide(
    title: mpLocator.appLocalizations.interfaceGuideTutorial,
    steps: _tutorialSteps,
  );

  static List<MPGuideStep> _tutorialSteps({required bool isTouch}) {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return <MPGuideStep>[
      MPGuideStep(
        title: texts.interfaceGuideMoveTitle,
        text: isTouch
            ? texts.interfaceGuideMoveTouch
            : texts.interfaceGuideMoveMouse,
        isDone: (_, MPGuideSnapshot before, MPGuideSnapshot now) =>
            (before.canvasScale != now.canvasScale) ||
            ((before.canvasTranslation - now.canvasTranslation).distance *
                    now.canvasScale >
                20),
      ),
      MPGuideStep(
        title: texts.interfaceGuideDrawTitle,
        text: isTouch
            ? texts.interfaceGuideDrawTouch
            : texts.interfaceGuideDrawMouse,
        highlight: (TH2FileEditController controller) =>
            _unlessOn(MPStyleCommands(controller).draw),
        isDone: (_, MPGuideSnapshot before, MPGuideSnapshot now) =>
            now.lines > before.lines,
      ),
      MPGuideStep(
        title: texts.interfaceGuidePointTitle,
        text: texts.interfaceGuidePointText,
        highlight: (TH2FileEditController controller) =>
            _unlessOn(MPStyleCommands(controller).point),
        isDone: (_, MPGuideSnapshot before, MPGuideSnapshot now) =>
            now.points > before.points,
      ),
      MPGuideStep(
        title: texts.interfaceGuideSelectTitle,
        text: texts.interfaceGuideSelectText,
        highlight: (TH2FileEditController controller) =>
            _unlessOn(MPStyleCommands(controller).select),
        isDone: (TH2FileEditController controller, _, _) =>
            MPStyleCommands(controller).hasSelection,
      ),
      MPGuideStep(
        title: texts.interfaceGuideUndoTitle,
        text: texts.interfaceGuideUndoText,
        highlight: (_) => 'undo',
        isDone: (_, MPGuideSnapshot before, MPGuideSnapshot now) =>
            (now.hasRedo && !before.hasRedo) ||
            (now.lines + now.points < before.lines + before.points),
      ),
      MPGuideStep(
        title: texts.interfaceGuideEndTitle,
        text: texts.interfaceGuideEndText,
        highlight: (_) => 'view',
      ),
    ];
  }

  static String? _unlessOn(MPStyleCommand command) =>
      command.isOn ? null : command.id;
}

/// The guide that shows, if any. Read these inside an `Observer`.
class MPGuides {
  static final Observable<MPGuide?> _current = Observable<MPGuide?>(null);
  static final Observable<int> _index = Observable<int>(0);
  static final Observable<bool> _isOpen = Observable<bool>(true);

  /// The one that comes back when another ends, with its step.
  static MPGuide? _kept;
  static int _keptIndex = 0;

  static MPGuide? get current => _current.value;

  static int get index => _index.value;

  static bool get isOpen => _isOpen.value;

  static void start(MPGuide guide, {int index = 0}) => runInAction(() {
    final MPGuide? previous = _current.value;

    if ((previous != null) && previous.isKept && !guide.isKept) {
      _kept = previous;
      _keptIndex = _index.value;
    }
    _current.value = guide;
    _index.value = index;
    _isOpen.value = true;
  });

  /// Starts the tutorial where nobody has seen it yet.
  static void startTutorialOnce() {
    if (!mpLocator.mpSettingsController.getBoolWithDefault(
      MPSettingID.Internal_TutorialSeen,
    )) {
      startTutorial();
    }
  }

  static void startTutorial() {
    mpLocator.mpSettingsController.setBool(
      MPSettingID.Internal_TutorialSeen,
      true,
    );
    start(MPGuide.tutorial());
  }

  static void goTo(int index) => runInAction(() {
    _index.value = index;
    _isOpen.value = true;
  });

  static void close() => runInAction(() {
    if (_current.value?.isKept ?? false) {
      _isOpen.value = false;
    } else {
      _current.value = _kept;
      _index.value = _keptIndex;
      _isOpen.value = true;
      _kept = null;
    }
  });

  /// Forgets everything, for the tests.
  static void reset() => runInAction(() {
    _current.value = null;
    _kept = null;
    _index.value = 0;
    _isOpen.value = true;
    _highlighted.value = null;
  });

  static final Observable<String?> _highlighted = Observable<String?>(null);

  /// The [MPStyleCommand.id] of the button the guide asks for.
  static String? get highlighted => _highlighted.value;

  static set highlighted(String? id) =>
      runInAction(() => _highlighted.value = id);
}

/// The step of the guide in use, over the drawing.
class MPGuideCard extends StatefulWidget {
  final TH2FileEditController controller;

  static const double _sideWidth = 250;

  const MPGuideCard({required this.controller, super.key});

  /// On a phone held sideways the drawing is in the middle, so the card is
  /// beside it. Large text needs more width.
  static bool _isAtSide(BuildContext context, MPStyleMetrics metrics) =>
      metrics.isShort && (MediaQuery.textScalerOf(context).scale(1) <= 1.2);

  /// What it takes at the right side of the page now, for the cards of the
  /// tools to stay beside it. Read it inside an `Observer`.
  static double sideRoom(BuildContext context, MPStyleMetrics metrics) =>
      ((MPGuides.current != null) &&
          MPGuides.isOpen &&
          _isAtSide(context, metrics))
      ? (_sideWidth * metrics.scale) + metrics.gap
      : 0;

  @override
  State<MPGuideCard> createState() => _MPGuideCardState();
}

class _MPGuideCardState extends State<MPGuideCard> {
  /// To see that it worked before the next step comes.
  static const Duration _doneTime = Duration(milliseconds: 1200);

  final List<ReactionDisposer> _disposers = <ReactionDisposer>[];
  ReactionDisposer? _doneReaction;
  Timer? _nextTimer;

  /// The view also moves by itself, as when a drawing opens: only what follows
  /// a touch, a click or the wheel was done by the user.
  bool _wasTouched = false;
  bool _isDone = false;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);

    /// Not while the widgets are built, as they follow what these change.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _disposers
        ..add(
          reaction(
            (_) => (MPGuides.current, MPGuides.index, _isActive),
            (_) => _startStep(),
            fireImmediately: true,
          ),
        )
        ..add(
          reaction((_) => _highlight(), (String? id) {
            if (_isActive) {
              MPGuides.highlighted = id;
            }
          }, fireImmediately: true),
        );
    });
  }

  /// The drawings in the other tabs are still there, and also have a card.
  bool get _isActive {
    final String? filename =
        mpLocator.mpGeneralController.activeWindow.activeFilename;

    return (filename != null) &&
        (mpLocator.mpGeneralController.getTH2FileEditControllerIfExists(
              filename,
            ) ==
            widget.controller);
  }

  String? _highlight() {
    final MPGuide? guide = MPGuides.current;

    return ((guide == null) || !MPGuides.isOpen || !_isActive)
        ? null
        : guide
              .steps(isTouch: MPInterfaceStyles.isTouch)[MPGuides.index]
              .highlight
              ?.call(widget.controller);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    for (final ReactionDisposer disposer in _disposers) {
      disposer();
    }
    _doneReaction?.call();
    _nextTimer?.cancel();
    super.dispose();
  }

  void _onPointer(PointerEvent event) {
    if ((event is PointerDownEvent) || (event is PointerSignalEvent)) {
      _wasTouched = true;
    }
  }

  void _startStep() {
    _doneReaction?.call();
    _doneReaction = null;
    _nextTimer?.cancel();
    _wasTouched = false;
    if (mounted && _isDone) {
      setState(() => _isDone = false);
    }

    final MPGuide? guide = MPGuides.current;

    if ((guide == null) || !_isActive) {
      return;
    }

    final TH2FileEditController controller = widget.controller;
    final MPGuideStep step = guide.steps(
      isTouch: MPInterfaceStyles.isTouch,
    )[MPGuides.index];

    step.onStart?.call(controller);

    final MPGuideStepTest? isDone = step.isDone;

    if (isDone == null) {
      return;
    }

    MPGuideSnapshot before = MPGuideSnapshot.of(controller);

    _doneReaction = autorun((_) {
      final MPGuideSnapshot now = MPGuideSnapshot.of(controller);
      final bool isDoneNow = isDone(controller, before, now);

      if (!_wasTouched) {
        before = now;
      } else if (isDoneNow && !_isDone) {
        _onDone();
      }
    });
  }

  void _onDone() {
    if (!mounted) {
      return;
    }

    setState(() => _isDone = true);

    final MPGuide guide = MPGuides.current!;
    final int next = MPGuides.index + 1;

    /// A step among others to pick from stays, to try it again.
    if (guide.hasContents ||
        (next >= guide.steps(isTouch: MPInterfaceStyles.isTouch).length)) {
      return;
    }
    _nextTimer = Timer(_doneTime, () => MPGuides.goTo(next));
  }

  @override
  Widget build(BuildContext context) => Observer(
    builder: (BuildContext context) {
      final MPGuide? guide = MPGuides.current;

      if (guide == null) {
        return const SizedBox.shrink();
      }

      final MPStyleScope scope = MPStyleScope.of(context);
      final MPStyleMetrics metrics = scope.metrics;

      /// These tools have a card of their own at the top.
      final bool isLow =
          widget.controller.isMeasuring ||
          widget.controller.suggestedWallsController.isShowing;

      final bool isAtSide = MPGuideCard._isAtSide(context, metrics);

      if (!MPGuides.isOpen) {
        return Align(
          alignment: isLow ? Alignment.bottomLeft : Alignment.topLeft,
          child: MPStylePill(
            child: MPStyleButton(
              key: const ValueKey<String>('MPGuideOpenButton'),
              MPStyleCommand(
                id: 'openGuide',
                label: guide.title,
                icon: Icons.lightbulb_outline,
                onTap: () => MPGuides.goTo(MPGuides.index),
              ),
              shape: MPStyleButtonShape.chip,
            ),
          ),
        );
      }

      return Align(
        alignment: Alignment(
          isAtSide ? 1 : ((metrics.isCompact || metrics.isShort) ? 0 : -1),
          isLow ? 1 : -1,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (isAtSide ? MPGuideCard._sideWidth : 380) * metrics.scale,

            /// Its text scrolls before it takes the page.
            maxHeight: metrics.isShort
                ? double.infinity
                : metrics.size.height * 0.45,
          ),
          child: LayoutBuilder(
            builder: (_, BoxConstraints constraints) => Observer(
              builder: (_) {
                final bool isTight =
                    constraints.maxHeight < (metrics.button * 3);
                final Widget card = _card(
                  scope,
                  MPGuides.current ?? guide,
                  isTight: isTight,
                );

                return isTight ? SingleChildScrollView(child: card) : card;
              },
            ),
          ),
        ),
      );
    },
  );

  /// [isTight]: with no room for more than the buttons and a line of text, all
  /// of it scrolls.
  Widget _card(MPStyleScope scope, MPGuide guide, {required bool isTight}) {
    final MPStyleTheme theme = scope.theme;
    final MPStyleMetrics metrics = scope.metrics;
    final AppLocalizations texts = mpLocator.appLocalizations;
    final List<MPGuideStep> steps = guide.steps(isTouch: metrics.isTouch);
    final int index = MPGuides.index.clamp(0, steps.length - 1);
    final MPGuideStep step = steps[index];
    final bool isLast = index == steps.length - 1;
    final TextStyle text = TextStyle(
      color: theme.onBar,
      fontSize: metrics.text,
      height: 1.35,
    );
    final Widget count = Text(
      texts.interfaceGuideStepOf(index + 1, steps.length),
      style: text.copyWith(color: theme.onBarSoft, fontSize: metrics.smallText),
    );

    final Widget body = Padding(
      padding: EdgeInsets.symmetric(horizontal: metrics.gap * 1.5),
      child: Text(step.text, style: text),
    );

    return Material(
      key: const ValueKey<String>('MPGuideCard'),
      color: theme.panel,
      elevation: 6,
      borderRadius: BorderRadius.circular(12 * metrics.scale),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(width: metrics.gap * 1.5),
              if (_isDone)
                Padding(
                  padding: EdgeInsets.only(right: metrics.gap / 2),
                  child: Icon(
                    Icons.check_circle,
                    size: 20 * metrics.scale,
                    color: theme.onBar,
                    semanticLabel: texts.interfaceGuideStepDone,
                  ),
                ),
              Expanded(
                child: Text(
                  step.title,
                  style: text.copyWith(
                    fontSize: 16 * metrics.scale,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              MPStyleButton(
                key: const ValueKey<String>('MPGuideCloseButton'),
                MPStyleCommand(
                  id: 'closeGuide',
                  label: texts.interfaceStyleCloseNamed(guide.title),
                  icon: guide.isKept ? Icons.expand_less : Icons.close,
                  onTap: MPGuides.close,
                ),
              ),
            ],
          ),
          if (isTight)
            body
          else
            Flexible(child: SingleChildScrollView(child: body)),
          Row(
            children: <Widget>[
              SizedBox(width: metrics.gap * 1.5),
              Expanded(
                child: guide.hasContents
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: _contents(scope, steps, index, count),
                      )
                    : count,
              ),
              if (index > 0)
                MPStyleButton(
                  key: const ValueKey<String>('MPGuideBackButton'),
                  MPStyleCommand(
                    id: 'guideBack',
                    label: texts.interfaceStyleBack,
                    icon: Icons.arrow_back,
                    onTap: () => MPGuides.goTo(index - 1),
                  ),
                ),
              MPStyleButton(
                key: const ValueKey<String>('MPGuideNextButton'),
                MPStyleCommand(
                  id: 'guideNext',
                  label: isLast
                      ? texts.interfaceGuideEnd
                      : texts.interfaceGuideNext,
                  icon: isLast ? Icons.check : Icons.arrow_forward,
                  onTap: isLast
                      ? MPGuides.close
                      : () => MPGuides.goTo(index + 1),
                ),
                shape: MPStyleButtonShape.chip,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _contents(
    MPStyleScope scope,
    List<MPGuideStep> steps,
    int index,
    Widget count,
  ) {
    final MPStyleMetrics metrics = scope.metrics;

    return PopupMenuButton<int>(
      key: const ValueKey<String>('MPGuideContentsButton'),
      tooltip: MPGuides.current!.title,
      initialValue: index,
      color: scope.theme.panel,
      onSelected: MPGuides.goTo,
      itemBuilder: (_) => <PopupMenuEntry<int>>[
        for (int i = 0; i < steps.length; i++)
          PopupMenuItem<int>(
            value: i,
            child: Text(
              '${i + 1}. ${steps[i].title}',
              style: TextStyle(
                color: scope.theme.onBar,
                fontSize: metrics.text,
                fontWeight: (i == index) ? FontWeight.w600 : null,
              ),
            ),
          ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: metrics.button),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.list, size: metrics.icon, color: scope.theme.onBar),
            SizedBox(width: metrics.gap / 2),
            Flexible(child: count),
          ],
        ),
      ),
    );
  }
}

/// A ring around [child], the button [id], while the guide asks for it. Of a
/// strip that scrolls, it comes into view.
class MPGuideHighlight extends StatefulWidget {
  final String id;
  final Widget child;

  const MPGuideHighlight({required this.id, required this.child, super.key});

  @override
  State<MPGuideHighlight> createState() => _MPGuideHighlightState();
}

class _MPGuideHighlightState extends State<MPGuideHighlight> {
  /// Seen on every bar of the styles, light or dark.
  static const Color _color = Color(0xFFD6006C);

  bool _isShown = false;

  @override
  Widget build(BuildContext context) => Observer(
    builder: (_) {
      final bool isAskedFor = MPGuides.highlighted == widget.id;

      if (isAskedFor && !_isShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(Scrollable.ensureVisible(context, alignment: 0.5));
          }
        });
      }
      _isShown = isAskedFor;

      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: isAskedFor ? Border.all(color: _color, width: 3) : null,
        ),
        child: widget.child,
      );
    },
  );
}
