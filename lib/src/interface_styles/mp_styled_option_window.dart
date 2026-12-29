// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:math' as math;

import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/widgets/types/mp_widget_position_type.dart';
import 'package:material_ui/material_ui.dart';

/// Where a window with options goes in the styles other than the classic one.
enum MPOptionWindowPlace {
  /// Across the bottom of a phone held upright, under the thumbs.
  sheet,

  /// At the right of a phone held sideways, as tall as it.
  side,

  /// Beside what it changes, where there is room for both.
  floating;

  static MPOptionWindowPlace of(MPStyleMetrics metrics) =>
      metrics.isCompact ? sheet : (metrics.isShort ? side : floating);
}

/// Gives the widgets of the toolkit in [child] the size of the style in use:
/// with a finger or a pen, everything that is pressed is at least 48 logical
/// pixels tall.
class MPOptionWindowTheme extends StatelessWidget {
  final Widget child;

  const MPOptionWindowTheme({required this.child, super.key});

  @override
  Widget build(BuildContext context) => Observer(
    builder: (BuildContext context) {
      final MediaQueryData media = MediaQuery.of(context);
      final MPStyleMetrics metrics = MPStyleMetrics.forSize(media.size);
      final ThemeData original = Theme.of(context);

      /// What is wrong with a value is read whole, also in a narrow window.
      final ThemeData theme = original.copyWith(
        inputDecorationTheme: original.inputDecorationTheme.copyWith(
          errorMaxLines: 4,
        ),
      );
      final Widget scaled = MediaQuery(
        data: media.copyWith(
          textScaler: TextScaler.linear(
            media.textScaler.scale(100) / 100 * metrics.scale,
          ),
        ),
        child: child,
      );

      return Theme(
        data: metrics.isTouch ? _touchTheme(theme, metrics.button) : theme,
        child: scaled,
      );
    },
  );

  static ThemeData _touchTheme(ThemeData theme, double target) {
    final ButtonStyle button = ButtonStyle(
      minimumSize: WidgetStatePropertyAll<Size>(Size(target * 1.5, target)),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.padded,
    );

    return theme.copyWith(
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      listTileTheme: theme.listTileTheme.copyWith(minTileHeight: target),
      elevatedButtonTheme: ElevatedButtonThemeData(style: button),
      filledButtonTheme: FilledButtonThemeData(style: button),
      outlinedButtonTheme: OutlinedButtonThemeData(style: button),
      textButtonTheme: TextButtonThemeData(style: button),
      menuButtonTheme: MenuButtonThemeData(style: button),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size.square(target)),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// The frame of a window with options, with its title and the button that
/// closes it always in sight over content that scrolls. It stays inside of
/// the app's window, over the keyboard, also when its content grows.
class MPStyledOptionWindow extends StatefulWidget {
  /// Given to what the window takes on the screen.
  final GlobalKey windowKey;
  final String title;

  /// Where the window wants to be, on the screen, and which of its points
  /// goes there.
  final Offset anchor;
  final MPWidgetPositionType anchorType;
  final VoidCallback? onClose;

  /// Puts around the whole window what gives it its keys.
  final Widget Function(Widget child) wrap;
  final List<Widget> children;

  const MPStyledOptionWindow({
    required this.windowKey,
    required this.title,
    required this.anchor,
    required this.anchorType,
    required this.onClose,
    required this.wrap,
    required this.children,
    super.key,
  });

  /// The context of what the window around [context] takes on the screen, or
  /// [orElse] outside of such a window.
  static BuildContext frameOf(
    BuildContext context, {
    required BuildContext orElse,
  }) =>
      context
          .findAncestorWidgetOfExactType<MPStyledOptionWindow>()
          ?.windowKey
          .currentContext ??
      orElse;

  @override
  State<MPStyledOptionWindow> createState() => _MPStyledOptionWindowState();
}

class _MPStyledOptionWindowState extends State<MPStyledOptionWindow> {
  final ScrollController _scrollController = ScrollController();

  /// The corner of the window, once it was moved by its title.
  Offset? _movedTo;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Observer(
    builder: (BuildContext context) {
      final MediaQueryData media = MediaQuery.of(context);
      final MPStyleMetrics metrics = MPStyleMetrics.forSize(media.size);
      final MPOptionWindowPlace place = MPOptionWindowPlace.of(metrics);
      final double radius = 14 * metrics.scale;

      return CustomSingleChildLayout(
        delegate: _MPOptionWindowLayout(
          place: place,
          room: EdgeInsets.only(
            left: media.padding.left,
            top: media.padding.top,
            right: media.padding.right,
            bottom: math.max(media.padding.bottom, media.viewInsets.bottom),
          ),
          isKeyboardOpen: media.viewInsets.bottom > 0,
          scale: metrics.scale,
          anchor: widget.anchor,
          anchorType: widget.anchorType,
          movedTo: _movedTo,
        ),
        child: Material(
          key: widget.windowKey,
          color: Theme.of(context).colorScheme.primaryFixed,
          elevation: 8,
          borderRadius: (place == MPOptionWindowPlace.sheet)
              ? BorderRadius.vertical(top: Radius.circular(radius))
              : BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          child: MPOptionWindowTheme(
            child: IntrinsicWidth(
              child: widget.wrap(
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _title(context, metrics, place),
                    Flexible(
                      child: Scrollbar(
                        controller: _scrollController,
                        child: SingleChildScrollView(
                          controller: _scrollController,
                          padding: EdgeInsets.fromLTRB(
                            metrics.gap,
                            0,
                            metrics.gap,
                            metrics.gap,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: widget.children,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _title(
    BuildContext context,
    MPStyleMetrics metrics,
    MPOptionWindowPlace place,
  ) {
    final Color color = Theme.of(context).colorScheme.onPrimaryFixed;
    final Widget title = ConstrainedBox(
      constraints: BoxConstraints(minHeight: metrics.button),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: metrics.gap * 2),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            widget.title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: color, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );

    return Row(
      children: <Widget>[
        Expanded(
          child: (place == MPOptionWindowPlace.floating)
              ? MouseRegion(
                  cursor: SystemMouseCursors.move,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => _movedTo = _corner,
                    onPanUpdate: (DragUpdateDetails details) => setState(
                      () => _movedTo = (_movedTo ?? _corner) + details.delta,
                    ),
                    onPanEnd: (_) => _movedTo = _corner,
                    child: title,
                  ),
                )
              : title,
        ),
        if (widget.onClose != null)
          SizedBox.square(
            dimension: metrics.button,
            child: IconButton(
              key: const ValueKey<String>('MPOverlayWindowCloseButton'),
              icon: const Icon(Icons.close),
              iconSize: metrics.icon,
              color: color,
              tooltip: mpLocator.appLocalizations.buttonClose,
              onPressed: widget.onClose,
            ),
          ),
      ],
    );
  }

  /// Where the window really is, after being kept inside of the app's.
  Offset get _corner {
    final RenderObject? box = widget.windowKey.currentContext
        ?.findRenderObject();

    return (box is RenderBox) ? box.localToGlobal(Offset.zero) : widget.anchor;
  }
}

class _MPOptionWindowLayout extends SingleChildLayoutDelegate {
  static const double _margin = 8;

  final MPOptionWindowPlace place;

  /// What the window can't use at each side: a notch, the keyboard.
  final EdgeInsets room;
  final bool isKeyboardOpen;
  final double scale;
  final Offset anchor;
  final MPWidgetPositionType anchorType;
  final Offset? movedTo;

  const _MPOptionWindowLayout({
    required this.place,
    required this.room,
    required this.isKeyboardOpen,
    required this.scale,
    required this.anchor,
    required this.anchorType,
    required this.movedTo,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final Size free = room.deflateSize(constraints.biggest);

    return switch (place) {
      /// Not to the top: some of the drawing stays in sight, to see what
      /// changes, unless the keyboard takes that room.
      MPOptionWindowPlace.sheet => BoxConstraints(
        minWidth: free.width,
        maxWidth: free.width,
        maxHeight: free.height * (isKeyboardOpen ? 1 : 0.7),
      ),
      MPOptionWindowPlace.side => BoxConstraints(
        minWidth: math.min(320 * scale, free.width * 0.5),
        maxWidth: math.min(420 * scale, free.width * 0.6),
        maxHeight: free.height,
      ),
      MPOptionWindowPlace.floating => BoxConstraints(
        minWidth: math.min(260 * scale, free.width - (_margin * 2)),
        maxWidth: math.min(520 * scale, free.width - (_margin * 2)),
        maxHeight: free.height - (_margin * 2),
      ),
    };
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final Rect free = room.deflateRect(Offset.zero & size);

    switch (place) {
      case MPOptionWindowPlace.sheet:
        return Offset(free.left, free.bottom - childSize.height);
      case MPOptionWindowPlace.side:
        return Offset(free.right - childSize.width, free.top);
      case MPOptionWindowPlace.floating:
        final Offset wanted =
            movedTo ??
            (anchor -
                switch (anchorType) {
                  MPWidgetPositionType.bottomCenter => childSize.bottomCenter(
                    Offset.zero,
                  ),
                  MPWidgetPositionType.bottomLeft => childSize.bottomLeft(
                    Offset.zero,
                  ),
                  MPWidgetPositionType.bottomRight => childSize.bottomRight(
                    Offset.zero,
                  ),
                  MPWidgetPositionType.center => childSize.center(Offset.zero),
                  MPWidgetPositionType.centerLeft => childSize.centerLeft(
                    Offset.zero,
                  ),
                  MPWidgetPositionType.centerRight => childSize.centerRight(
                    Offset.zero,
                  ),
                  MPWidgetPositionType.topCenter => childSize.topCenter(
                    Offset.zero,
                  ),
                  MPWidgetPositionType.topLeft => Offset.zero,
                  MPWidgetPositionType.topRight => childSize.topRight(
                    Offset.zero,
                  ),
                });

        /// Of a window with no room for both sides, the start stays in sight.
        double inside(double value, double start, double end) =>
            math.max(start, math.min(value, end));

        return Offset(
          inside(
            wanted.dx,
            free.left + _margin,
            free.right - _margin - childSize.width,
          ),
          inside(
            wanted.dy,
            free.top + _margin,
            free.bottom - _margin - childSize.height,
          ),
        );
    }
  }

  @override
  bool shouldRelayout(_MPOptionWindowLayout oldDelegate) =>
      (place != oldDelegate.place) ||
      (room != oldDelegate.room) ||
      (isKeyboardOpen != oldDelegate.isKeyboardOpen) ||
      (scale != oldDelegate.scale) ||
      (anchor != oldDelegate.anchor) ||
      (anchorType != oldDelegate.anchorType) ||
      (movedTo != oldDelegate.movedTo);
}

/// The fields of an option beside each other, or one under the other where
/// the window has no room for that. In the classic style they are always a
/// [Row].
class MPOptionFieldsRow extends StatelessWidget {
  static const double _space = 8;

  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;
  final MainAxisSize mainAxisSize;
  final List<Widget> children;

  const MPOptionFieldsRow({
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.mainAxisSize = MainAxisSize.max,
    super.key,
  });

  @override
  Widget build(BuildContext context) => MPInterfaceStyles.isClassic
      ? Row(
          crossAxisAlignment: crossAxisAlignment,
          mainAxisAlignment: mainAxisAlignment,
          mainAxisSize: mainAxisSize,
          children: children,
        )
      : Wrap(
          spacing: _space,

          /// The label of a field sits on its border.
          runSpacing: _space * 1.5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (final Widget child in children)
              if ((child is! SizedBox) || (child.child != null)) child,
          ],
        );
}
