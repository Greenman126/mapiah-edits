// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/interface_styles/mp_canvas_gestures.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_theme.dart';
import 'package:mapiah/src/interface_styles/mp_style_wall_warnings.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_styled_editor.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_catalog.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Where in the ring a direction or a tap falls.
@immutable
class MPRadialHit {
  /// The sector of the inner ring, or the place in the outer one.
  final int index;
  final bool isOuter;

  const MPRadialHit(this.index, {this.isOuter = false});

  @override
  bool operator ==(Object other) =>
      (other is MPRadialHit) &&
      (other.index == index) &&
      (other.isOuter == isOuter);

  @override
  int get hashCode => Object.hash(index, isOuter);
}

/// The sizes of the ring and what is where in it.
@immutable
class MPRadialGeometry {
  static const int sectors = 8;

  /// Under this distance no direction was chosen.
  final double hub;
  final double inner;
  final double outer;

  const MPRadialGeometry._(this.hub, this.inner, this.outer);

  /// As big as asked, or as what fits in [page].
  factory MPRadialGeometry.of(MPStyleMetrics metrics, Size page) {
    final double wanted = (metrics.isTouch ? 182 : 164) * metrics.scale;
    final double outer = math.min(wanted, (page.shortestSide / 2) - 4);

    return MPRadialGeometry._(outer * 0.17, outer * 0.63, outer);
  }

  Offset sectorCenter(int index) => Offset.fromDirection(
    (index * 2 * math.pi / sectors) - (math.pi / 2),
    (hub + inner) / 2 * 1.08,
  );

  Offset outerCenter(int index, int count) => Offset.fromDirection(
    (index * 2 * math.pi / count) - (math.pi / 2),
    (inner + outer) / 2,
  );

  /// What [offset] from the center points at. A [isMark], a stroke too fast
  /// to have read the ring, counts only by its direction, however long it
  /// is, as in Kurtenbach and Buxton's marking menus.
  MPRadialHit? hit(
    Offset offset, {
    required int outerCount,
    bool isMark = false,
  }) {
    final double distance = offset.distance;

    if (distance < hub) {
      return null;
    }

    final double turn = ((offset.direction / (2 * math.pi)) + 1.25) % 1;

    if (isMark || (distance <= inner)) {
      return MPRadialHit((turn * sectors).round() % sectors);
    }

    if ((distance > (outer * 1.15)) || (outerCount == 0)) {
      return null;
    }

    return MPRadialHit((turn * outerCount).round() % outerCount, isOuter: true);
  }
}

/// Only the page, with a ring of tools that opens under the pointer: around
/// the right mouse button or, on a touch screen, from a button at the corner.
///
/// A drag in the direction of a tool gets it without waiting for the ring.
/// Kurtenbach and Buxton (CHI 1994) measured such marks several times faster
/// than reading the menu, and the ring itself teaches them.
class MPRadialLayout extends StatefulWidget {
  final TH2FileEditController controller;
  final Widget page;

  const MPRadialLayout({
    required this.controller,
    required this.page,
    super.key,
  });

  @override
  State<MPRadialLayout> createState() => _MPRadialLayoutState();
}

class _MPRadialLayoutState extends State<MPRadialLayout> {
  /// The ring waits this long to show, so that marks don't flash it.
  static const Duration _showDelay = Duration(milliseconds: 120);
  static const Duration _markTime = Duration(milliseconds: 280);

  Size _pageSize = Size.zero;
  Offset? _center;
  bool _isShown = false;
  bool _showsToolsOfSelection = true;
  MPRadialHit? _pointed;

  /// The pointer that opened the ring, while it is still down.
  int? _heldPointer;
  Offset _pressPosition = Offset.zero;
  Duration _pressTime = Duration.zero;
  Timer? _showTimer;

  TH2FileEditController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    MPCanvasGestures.secondaryButtonHandlers[controller] = _onSecondary;
  }

  @override
  void dispose() {
    MPCanvasGestures.secondaryButtonHandlers[controller] = null;
    _showTimer?.cancel();
    super.dispose();
  }

  List<MPStyleCommand> get _commands {
    final MPStyleCommands commands = MPStyleCommands(controller);

    return (commands.hasSelection && _showsToolsOfSelection)
        ? <MPStyleCommand>[
            commands.options,
            commands.duplicate,
            commands.reverse,
            commands.smooth,
            commands.delete,
            commands.editPoints,
            commands.deselect,
            commands.simplify,
          ]
        : <MPStyleCommand>[
            commands.draw,
            commands.line,
            commands.point,
            commands.area,
            MPStyleCommand(
              id: 'allSymbols',
              label: mpLocator.appLocalizations.interfaceStyleSymbolsAll,
              icon: Icons.apps,
              onTap: () => showMPSymbolBrowser(context, controller),
            ),
            commands.editPoints,
            commands.select,
            commands.undo,
          ];
  }

  bool _onSecondary(PointerEvent event) {
    if (event is PointerDownEvent) {
      controller.overlayWindowController.clearOverlayWindows();
      _open(event, at: event.localPosition);

      return true;
    }

    if ((_heldPointer == null) || (event.pointer != _heldPointer)) {
      return false;
    }

    if (event is PointerMoveEvent) {
      _drag(event);
    } else if (event is PointerUpEvent) {
      _release(event);
    }

    return true;
  }

  void _open(PointerDownEvent event, {required Offset at}) {
    final double outer = _geometry.outer;

    _showTimer?.cancel();
    _showTimer = Timer(_showDelay, () => setState(() => _isShown = true));
    setState(() {
      _heldPointer = event.pointer;
      _pressPosition = event.position;
      _pressTime = event.timeStamp;
      _isShown = false;
      _pointed = null;
      _showsToolsOfSelection = true;

      /// All of the ring on the page.
      _center = Offset(
        at.dx.clamp(outer, math.max(outer, _pageSize.width - outer)),
        at.dy.clamp(outer, math.max(outer, _pageSize.height - outer)),
      );
    });
  }

  void _drag(PointerMoveEvent event) {
    final MPRadialHit? pointed = _geometry.hit(
      event.position - _pressPosition,
      outerCount: MPSymbolCatalog.favorites.length,
    );

    if (pointed != _pointed) {
      setState(() => _pointed = pointed);
    }
  }

  void _release(PointerUpEvent event) {
    final MPRadialHit? hit = _geometry.hit(
      event.position - _pressPosition,
      outerCount: MPSymbolCatalog.favorites.length,
      isMark: (event.timeStamp - _pressTime) < _markTime,
    );

    _heldPointer = null;
    if (hit == null) {
      /// A click: the ring stays, for a second one.
      _showTimer?.cancel();
      setState(() => _isShown = true);
    } else {
      _pick(hit);
    }
  }

  void _pick(MPRadialHit hit) {
    final List<MPStyleCommand> commands = _commands;
    final List<MPPLATypeSubtype> favorites = MPSymbolCatalog.favorites;

    _close();
    if (hit.isOuter) {
      if (hit.index < favorites.length) {
        MPSymbolCatalog.use(controller, favorites[hit.index]);
      }
    } else {
      commands[hit.index].onTap?.call();
    }
  }

  void _close() {
    _showTimer?.cancel();
    setState(() {
      _center = null;
      _isShown = false;
      _pointed = null;
      _heldPointer = null;
    });
  }

  MPRadialGeometry get _geometry =>
      MPRadialGeometry.of(MPStyleScope.of(context).metrics, _pageSize);

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;
    final bool isLeftHanded = MPInterfaceStyles.isLeftHanded;
    final Widget puck = _puck(scope);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _pageSize = constraints.biggest;

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            widget.page,
            Positioned(
              left: metrics.gap,
              right: metrics.gap,
              top: metrics.button + (metrics.gap * 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _corner(scope),
                  SizedBox(height: metrics.gap),
                  MPStyleWallWarnings(controller: controller),
                ],
              ),
            ),
            Positioned(
              left: metrics.gap,
              right: metrics.gap,

              /// Over the scale of the drawing where there is no room beside
              /// it.
              bottom: metrics.isCompact ? 44 : metrics.gap,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (isLeftHanded) ...<Widget>[
                    puck,
                    SizedBox(width: metrics.gap),
                  ],
                  Expanded(
                    child: Align(
                      alignment: metrics.isCompact
                          ? (isLeftHanded
                                ? Alignment.bottomLeft
                                : Alignment.bottomRight)
                          : Alignment.bottomCenter,
                      heightFactor: 1,
                      child: _toolInUse(scope),
                    ),
                  ),
                  if (!isLeftHanded) ...<Widget>[
                    SizedBox(width: metrics.gap),
                    puck,
                  ],
                ],
              ),
            ),
            if (_center != null) _ring(context, scope),
          ],
        );
      },
    );
  }

  Widget _corner(MPStyleScope scope) => MPStylePill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MPScrapPicker(controller: controller),
        if (scope.metrics.isTouch || scope.metrics.isCompact)
          Observer(
            builder: (_) =>
                MPStyleButton(MPStyleCommands(controller).zoomToFit),
          )
        else
          MPZoomControls(controller: controller),
      ],
    ),
  );

  /// Opens the ring on a touch screen. A drag that starts on it chooses, as
  /// one with the right mouse button does.
  Widget _puck(MPStyleScope scope) {
    final double size = 64 * scope.metrics.scale;

    return Semantics(
      button: true,
      label: mpLocator.appLocalizations.interfaceStyleTools,
      onTap: () => _openByTap(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (PointerDownEvent event) {
          MPInterfaceStyles.isTouch = event.kind != PointerDeviceKind.mouse;
          _open(event, at: _pageSize.center(Offset.zero));
        },
        onPointerMove: (PointerMoveEvent event) {
          if (event.pointer == _heldPointer) {
            _drag(event);
          }
        },
        onPointerUp: (PointerUpEvent event) {
          if (event.pointer == _heldPointer) {
            _release(event);
          }
        },
        onPointerCancel: (_) => _close(),
        child: Material(
          key: const ValueKey<String>('MPRadialPuck'),
          color: scope.theme.bar,
          elevation: 4,
          shape: const CircleBorder(),
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              Icons.radar,
              size: size * 0.5,
              color: scope.theme.accent,
            ),
          ),
        ),
      ),
    );
  }

  void _openByTap() => setState(() {
    _center = _pageSize.center(Offset.zero);
    _isShown = true;
    _showsToolsOfSelection = true;
  });

  /// What a touch on the page will do, by name and by its symbol.
  Widget _toolInUse(MPStyleScope scope) {
    final MPStyleMetrics metrics = scope.metrics;

    return Observer(
      builder: (_) {
        final MPStyleCommands commands = MPStyleCommands(controller);
        final MPPLATypeSubtype? symbol = MPSymbolCatalog.inUse(controller);
        final MPStyleCommand? tool = commands.tools
            .where((MPStyleCommand tool) => tool.isOn)
            .firstOrNull;

        if (commands.isDrawingLine) {
          return MPFinishLineButton(controller: controller);
        }

        return MPStylePill(
          child: InkWell(
            onTap: () => showMPSymbolBrowser(context, controller),
            child: Container(
              constraints: BoxConstraints(minHeight: metrics.button),
              padding: EdgeInsets.symmetric(
                horizontal: metrics.gap,
                vertical: 4 * metrics.scale,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (symbol != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5 * metrics.scale),
                      child: MPSymbolPicture(
                        symbol: symbol,
                        controller: controller,
                        size: 32 * metrics.scale,
                      ),
                    )
                  else
                    Icon(
                      tool?.icon ?? Icons.near_me_outlined,
                      size: metrics.icon,
                      color: scope.theme.accent,
                    ),
                  SizedBox(width: metrics.gap),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          (symbol == null)
                              ? (tool?.label ??
                                    mpLocator
                                        .appLocalizations
                                        .interfaceStyleToolSelect)
                              : MPSymbolCatalog.nameOf(symbol),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scope.theme.onBar,
                            fontSize: metrics.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (!metrics.isShort)
                          Text(
                            metrics.isTouch
                                ? mpLocator
                                      .appLocalizations
                                      .interfaceStyleRadialHintTouch
                                : mpLocator
                                      .appLocalizations
                                      .interfaceStyleRadialHintMouse,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scope.theme.onBarSoft,
                              fontSize: metrics.smallText,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _ring(BuildContext context, MPStyleScope scope) {
    final MPRadialGeometry geometry = _geometry;
    final Offset center = _center!;

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: _heldPointer != null,
        child: MouseRegion(
          onHover: (PointerHoverEvent event) {
            final MPRadialHit? pointed = geometry.hit(
              event.localPosition - center,
              outerCount: MPSymbolCatalog.favorites.length,
            );

            if (pointed != _pointed) {
              setState(() => _pointed = pointed);
            }
          },
          child: GestureDetector(
            key: const ValueKey<String>('MPRadialRing'),
            behavior: HitTestBehavior.opaque,
            onSecondaryTap: _close,
            onTapUp: (TapUpDetails details) {
              final Offset offset = details.localPosition - center;
              final MPRadialHit? hit = geometry.hit(
                offset,
                outerCount: MPSymbolCatalog.favorites.length,
              );

              if (hit != null) {
                _pick(hit);
              } else if (offset.distance < geometry.hub) {
                if (MPStyleCommands(controller).hasSelection) {
                  setState(
                    () => _showsToolsOfSelection = !_showsToolsOfSelection,
                  );
                } else {
                  _close();
                }
              } else {
                _close();
              }
            },
            child: !_isShown
                ? null
                : Stack(
                    children: <Widget>[
                      Positioned(
                        left: center.dx - geometry.outer,
                        top: center.dy - geometry.outer,
                        width: geometry.outer * 2,
                        height: geometry.outer * 2,
                        child: Observer(
                          builder: (_) => _ringContent(scope, geometry),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _ringContent(MPStyleScope scope, MPRadialGeometry geometry) {
    final MPStyleTheme theme = scope.theme;
    final List<MPStyleCommand> commands = _commands;
    final List<MPPLATypeSubtype> favorites = MPSymbolCatalog.favorites;
    final Offset middle = Offset(geometry.outer, geometry.outer);
    final double sectorSize = (geometry.inner - geometry.hub) * 0.98;
    final double discSize = math.min(
      (geometry.outer - geometry.inner) * 0.86,
      ((geometry.inner + geometry.outer) / 2) *
          2 *
          math.sin(math.pi / math.max(favorites.length, 3)) *
          0.92,
    );

    Widget at(Offset offset, double size, Widget child) => Positioned(
      left: middle.dx + offset.dx - (size / 2),
      top: middle.dy + offset.dy - (size / 2),
      width: size,
      height: size,
      child: child,
    );

    final MPRadialHit? pointed = _pointed;
    final String hubText = MPStyleCommands(controller).hasSelection
        ? (_showsToolsOfSelection
              ? mpLocator.appLocalizations.interfaceStyleTools
              : mpLocator.appLocalizations.interfaceStyleBack)
        : '';

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: CustomPaint(
            painter: _MPRingPainter(
              geometry: geometry,
              theme: theme,
              pointed: pointed,
              isPointedEnabled:
                  (pointed != null) &&
                  !pointed.isOuter &&
                  commands[pointed.index].isEnabled,
            ),
          ),
        ),
        for (int i = 0; i < commands.length; i++)
          at(
            geometry.sectorCenter(i),
            sectorSize,
            _sector(
              scope,
              commands[i],
              isPointed: pointed == MPRadialHit(i),
              size: sectorSize,
            ),
          ),
        for (int i = 0; i < favorites.length; i++)
          at(
            geometry.outerCenter(i, favorites.length),
            discSize,
            Semantics(
              button: true,
              label: MPSymbolCatalog.nameOf(favorites[i]),
              onTap: () => _pick(MPRadialHit(i, isOuter: true)),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: (pointed == MPRadialHit(i, isOuter: true))
                        ? theme.accent
                        : theme.line,
                    width: (pointed == MPRadialHit(i, isOuter: true)) ? 4 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: ClipOval(
                  child: MPSymbolPicture(
                    symbol: favorites[i],
                    controller: controller,
                    size: discSize * 0.72,
                  ),
                ),
              ),
            ),
          ),
        at(
          Offset.zero,
          geometry.hub * 2,
          Center(
            child: FittedBox(
              child: Text(
                hubText,
                style: TextStyle(
                  color: theme.accent,
                  fontSize: scope.metrics.smallText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),

        /// The symbols of the outer ring have no room for their names.
        if ((pointed != null) && pointed.isOuter)
          Center(
            child: MPStylePill(
              child: Padding(
                padding: EdgeInsets.all(scope.metrics.gap),
                child: Text(
                  MPSymbolCatalog.nameOf(favorites[pointed.index]),
                  style: TextStyle(
                    color: theme.onBar,
                    fontSize: scope.metrics.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sector(
    MPStyleScope scope,
    MPStyleCommand command, {
    required bool isPointed,
    required double size,
  }) {
    final Color color = !command.isEnabled
        ? scope.theme.onBar.withValues(alpha: 0.4)
        : (isPointed
              ? scope.theme.onAccent
              : (command.isOn ? scope.theme.accent : scope.theme.onBar));

    return Semantics(
      button: true,
      enabled: command.isEnabled,
      label: command.label,
      excludeSemantics: true,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(command.icon, size: size * 0.38, color: color),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: size),
                child: Text(
                  command.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    color: color,
                    fontSize: size * 0.185,
                    height: 1.05,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MPRingPainter extends CustomPainter {
  final MPRadialGeometry geometry;
  final MPStyleTheme theme;
  final MPRadialHit? pointed;
  final bool isPointedEnabled;

  const _MPRingPainter({
    required this.geometry,
    required this.theme,
    required this.pointed,
    required this.isPointedEnabled,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final Paint fill = Paint()..isAntiAlias = true;

    /// The drawing still shows a little behind the favorites.
    canvas.drawCircle(
      center,
      geometry.outer,
      fill..color = theme.bar.withValues(alpha: 0.78),
    );
    canvas.drawCircle(center, geometry.inner, fill..color = theme.bar);

    const double sweep = 2 * math.pi / MPRadialGeometry.sectors;

    if ((pointed != null) && !pointed!.isOuter && isPointedEnabled) {
      final double start = (pointed!.index * sweep) - (math.pi / 2) - sweep / 2;

      canvas.drawPath(
        Path()
          ..arcTo(
            Rect.fromCircle(center: center, radius: geometry.inner),
            start,
            sweep,
            true,
          )
          ..arcTo(
            Rect.fromCircle(center: center, radius: geometry.hub),
            start + sweep,
            -sweep,
            false,
          )
          ..close(),
        fill..color = theme.accent,
      );
    }

    final Paint line = Paint()
      ..color = theme.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (int i = 0; i < MPRadialGeometry.sectors; i++) {
      final double angle = (i + 0.5) * sweep;

      canvas.drawLine(
        center + Offset.fromDirection(angle, geometry.hub),
        center + Offset.fromDirection(angle, geometry.inner),
        line,
      );
    }
    canvas.drawCircle(center, geometry.hub, fill..color = theme.panel);
    canvas.drawCircle(center, geometry.hub, line);
    canvas.drawCircle(center, geometry.inner, line);
  }

  @override
  bool shouldRepaint(covariant _MPRingPainter oldDelegate) =>
      (pointed != oldDelegate.pointed) ||
      (isPointedEnabled != oldDelegate.isPointedEnabled) ||
      (geometry.outer != oldDelegate.geometry.outer);
}
