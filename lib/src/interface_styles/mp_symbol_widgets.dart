// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_area_type.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:mapiah/src/dark_theme/mp_dark_theme.dart';
import 'package:mapiah/src/interface_styles/mp_interface_styles.dart';
import 'package:mapiah/src/interface_styles/mp_style_commands.dart';
import 'package:mapiah/src/interface_styles/mp_style_scope.dart';
import 'package:mapiah/src/interface_styles/mp_style_theme.dart';
import 'package:mapiah/src/interface_styles/mp_style_widgets.dart';
import 'package:mapiah/src/interface_styles/mp_symbol_catalog.dart';
import 'package:mapiah/src/painters/th2_element_type_icon_painter.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:material_ui/material_ui.dart';

/// The symbol as the map draws it, on white.
class MPSymbolPicture extends StatelessWidget {
  final MPPLATypeSubtype symbol;
  final TH2FileEditController controller;
  final double size;

  const MPSymbolPicture({
    required this.symbol,
    required this.controller,
    required this.size,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final (THElementType, Enum) kind = switch (symbol.pla) {
      MPPLAType.line => (
        THElementType.line,
        THLineType.fromString(symbol.type),
      ),
      MPPLAType.point => (
        THElementType.point,
        THPointType.fromString(symbol.type),
      ),
      MPPLAType.area => (
        THElementType.area,
        THAreaType.fromString(symbol.type),
      ),
    };

    return SizedBox.square(
      dimension: size,
      child: ClipRect(
        child: Transform.scale(
          /// The symbols leave a wide margin in their own small icons.
          scale: 1.3,
          child: FittedBox(
            child: CustomPaint(
              size: TH2ElementTypePreviewRecorder.iconSize,
              painter: TH2ElementTypeIconPainter(
                previewKey: TH2ElementTypePreviewKey(
                  kind: kind.$1,
                  type: kind.$2,
                  subtype: (symbol.hasSubtype && (symbol.pla != MPPLAType.area))
                      ? symbol.subtype
                      : mpNoSubtypeID,
                  visualizationMethod:
                      mpLocator.mpSettingsController.tH2EditVisualizationMethod,
                  devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                  outlineColor: const Color(0x00FFFFFF),
                  interiorColor: const Color(0xFFFFFFFF),
                ),
                visualController: controller.visualController,
                cache: mpLocator.th2ElementTypePreviewCache,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A symbol to pick: its picture and its name.
class MPSymbolTile extends StatelessWidget {
  final MPPLATypeSubtype symbol;
  final TH2FileEditController controller;
  final double width;
  final double pictureSize;
  final VoidCallback? onTap;

  /// The options that [symbol] was saved with, if it was.
  final MPSavedSymbol? saved;

  /// While the favorites are being chosen, whether this is one.
  final bool? isStarred;

  const MPSymbolTile({
    required this.symbol,
    required this.controller,
    required this.width,
    required this.pictureSize,
    this.onTap,
    this.saved,
    this.isStarred,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleTheme theme = scope.theme;
    final MPStyleMetrics metrics = scope.metrics;

    final MPSavedSymbol? saved = this.saved;

    return Observer(
      builder: (_) {
        final bool isInUse =
            (MPSymbolCatalog.inUse(controller) == symbol) &&
            (controller.defaultOptionsController.savedSymbolInUse == saved) &&
            (isStarred == null);
        final Color color = isInUse ? theme.onAccent : theme.onBar;
        final String options = saved?.shortOptions ?? '';
        final String name = options.isEmpty
            ? MPSymbolCatalog.nameOf(symbol)
            : '${MPSymbolCatalog.nameOf(symbol)} ($options)';
        final VoidCallback onTap =
            this.onTap ??
            () => (saved == null)
                ? MPSymbolCatalog.use(controller, symbol)
                : MPSymbolCatalog.useSaved(controller, saved);

        return Semantics(
          button: true,
          selected: isInUse,
          label: name,
          excludeSemantics: true,
          onTap: onTap,
          child: Tooltip(
            message: name,
            waitDuration: const Duration(milliseconds: 500),
            child: Material(
              color: isInUse ? theme.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(8 * metrics.scale),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: width,
                  child: Padding(
                    padding: EdgeInsets.all(3 * metrics.scale),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                5 * metrics.scale,
                              ),
                              child: MPDarkTheme.drawing(
                                child: MPSymbolPicture(
                                  symbol: symbol,
                                  controller: controller,
                                  size: pictureSize,
                                ),
                              ),
                            ),
                            if ((isStarred == null) && (saved != null))
                              Positioned(
                                right: -8 * metrics.scale,
                                top: -4 * metrics.scale,
                                child: Icon(
                                  Icons.bookmark,
                                  size: 16 * metrics.scale,
                                  color: const Color(0xFFB36B00),
                                ),
                              ),
                            if (isStarred != null)
                              Positioned(
                                right: -8 * metrics.scale,
                                top: -4 * metrics.scale,
                                child: Icon(
                                  isStarred! ? Icons.star : Icons.star_border,
                                  size: 20 * metrics.scale,
                                  color: const Color(0xFFB36B00),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: 2 * metrics.scale),
                        Text(
                          name.replaceAll(':', ': '),
                          style: TextStyle(
                            color: color,
                            fontSize: 11 * metrics.scale,
                            height: 1.12,
                          ),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// All the symbols, by kind and by what they show, with a search that also
/// finds commands.
class MPSymbolBrowser extends StatefulWidget {
  final TH2FileEditController controller;

  /// Called after something was picked.
  final VoidCallback? onPicked;
  final bool isSearchFocused;

  /// Whether the favorites are shown above the others.
  final bool showFavorites;

  const MPSymbolBrowser({
    required this.controller,
    this.onPicked,
    this.isSearchFocused = false,
    this.showFavorites = true,
    super.key,
  });

  @override
  State<MPSymbolBrowser> createState() => _MPSymbolBrowserState();
}

class _MPSymbolBrowserState extends State<MPSymbolBrowser> {
  final TextEditingController _query = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  MPPLAType _kind = MPPLAType.line;
  bool _isChoosingFavorites = false;

  @override
  void initState() {
    super.initState();
    _kind =
        MPSymbolCatalog.inUse(widget.controller)?.pla ??
        MPSymbolCatalog.kinds.first;
  }

  @override
  void dispose() {
    _query.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MPStyleScope scope = MPStyleScope.of(context);
    final MPStyleMetrics metrics = scope.metrics;
    final bool isSearching = _query.text.trim().isNotEmpty;

    return Observer(
      builder: (_) {
        final int favoritesCount = MPSymbolCatalog.favorites.length;

        return Column(
          children: <Widget>[
            Padding(
              padding: EdgeInsets.all(metrics.gap),
              child: Row(
                children: <Widget>[
                  Expanded(child: _searchField(scope)),
                  SizedBox(width: metrics.gap / 2),
                  MPStyleButton(
                    MPStyleCommand(
                      id: 'chooseFavorites',
                      label: _isChoosingFavorites
                          ? mpLocator
                                .appLocalizations
                                .interfaceStyleFavoritesDone
                          : mpLocator
                                .appLocalizations
                                .interfaceStyleFavoritesChoose,
                      icon: _isChoosingFavorites
                          ? Icons.check
                          : Icons.star_border,
                      isOn: _isChoosingFavorites,
                      onTap: () => setState(
                        () => _isChoosingFavorites = !_isChoosingFavorites,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_isChoosingFavorites)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: metrics.gap),
                child: Text(
                  mpLocator.appLocalizations.interfaceStyleFavoritesCount(
                    favoritesCount,
                    MPSymbolCatalog.maxFavorites,
                  ),
                  style: TextStyle(
                    color: scope.theme.onBarSoft,
                    fontSize: metrics.smallText,
                  ),
                ),
              ),
            if (!isSearching) _kindPicker(scope),
            Expanded(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) =>
                    Scrollbar(
                      controller: _scrollController,
                      child: CustomScrollView(
                        controller: _scrollController,
                        slivers: isSearching
                            ? _results(scope, constraints.maxWidth)
                            : _groups(scope, constraints.maxWidth),
                      ),
                    ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _searchField(MPStyleScope scope) {
    final MPStyleMetrics metrics = scope.metrics;

    return SizedBox(
      height: metrics.button,
      child: TextField(
        controller: _query,
        autofocus: widget.isSearchFocused,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _pickFirst(),
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(fontSize: metrics.text, color: scope.theme.onBar),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: metrics.gap),
          hintText: mpLocator.appLocalizations.interfaceStyleFindHint,
          hintStyle: TextStyle(
            fontSize: metrics.text,
            color: scope.theme.onBarSoft,
          ),
          hintMaxLines: 1,
          prefixIcon: Icon(Icons.search, size: metrics.icon),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8 * metrics.scale),
          ),
        ),
      ),
    );
  }

  Widget _kindPicker(MPStyleScope scope) {
    final MPStyleMetrics metrics = scope.metrics;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: metrics.gap),
      child: Row(
        children: <Widget>[
          for (final MPPLAType kind in MPSymbolCatalog.kinds)
            Expanded(
              child: Semantics(
                button: true,
                selected: kind == _kind,
                child: InkWell(
                  onTap: () {
                    setState(() => _kind = kind);
                    if (_scrollController.hasClients) {
                      _scrollController.jumpTo(0);
                    }
                  },
                  child: Container(
                    height: metrics.button,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: (kind == _kind)
                              ? scope.theme.accent
                              : scope.theme.line,
                          width: (kind == _kind) ? 3 : 1,
                        ),
                      ),
                    ),
                    child: Text(
                      MPSymbolCatalog.kindName(kind),
                      maxLines: 1,
                      style: TextStyle(
                        color: (kind == _kind)
                            ? scope.theme.onBar
                            : scope.theme.onBarSoft,
                        fontSize: metrics.text,
                        fontWeight: (kind == _kind)
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _groups(MPStyleScope scope, double width) => <Widget>[
    if (widget.showFavorites && !_isChoosingFavorites) ...<Widget>[
      _title(scope, mpLocator.appLocalizations.interfaceStyleFavorites),
      _grid(scope, width, MPSymbolCatalog.favorites),
    ],
    if (MPSavedSymbols.all.isNotEmpty) ...<Widget>[
      _title(scope, mpLocator.appLocalizations.quickDrawingSavedSymbols),
      _savedGrid(scope, width),
    ],
    for (final MPSymbolGroup group in MPSymbolCatalog.of(_kind)) ...<Widget>[
      _title(scope, group.title),
      _grid(scope, width, group.symbols),
    ],
    SliverToBoxAdapter(child: SizedBox(height: scope.metrics.gap)),
  ];

  List<Widget> _results(MPStyleScope scope, double width) {
    final List<MPPLATypeSubtype> symbols = MPSymbolCatalog.search(_query.text);
    final List<MPStyleCommand> commands = _foundCommands;

    if (symbols.isEmpty && commands.isEmpty) {
      return <Widget>[
        _title(scope, mpLocator.appLocalizations.interfaceStyleFindNothing),
      ];
    }

    return <Widget>[
      if (symbols.isNotEmpty) ...<Widget>[
        _title(scope, mpLocator.appLocalizations.interfaceStyleSymbols),
        _grid(scope, width, symbols),
      ],
      if (commands.isNotEmpty && !_isChoosingFavorites) ...<Widget>[
        _title(scope, mpLocator.appLocalizations.interfaceStyleCommands),
        SliverList.list(
          children: <Widget>[
            for (final MPStyleCommand command in commands)
              Align(
                alignment: Alignment.centerLeft,
                child: MPStyleButton(
                  MPStyleCommand(
                    id: command.id,
                    label: (command.shortcut?.keys.isNotEmpty ?? false)
                        ? '${command.label}   ${command.shortcut!.label}'
                        : command.label,
                    icon: command.icon,
                    isOn: command.isOn,
                    onTap: () => _run(command),
                  ),
                  shape: MPStyleButtonShape.chip,
                ),
              ),
          ],
        ),
      ],
      SliverToBoxAdapter(child: SizedBox(height: scope.metrics.gap)),
    ];
  }

  List<MPStyleCommand> get _foundCommands {
    final String query = _query.text.trim().toLowerCase();

    return MPStyleCommands(widget.controller).all
        .where(
          (MPStyleCommand command) =>
              command.isEnabled && command.label.toLowerCase().contains(query),
        )
        .toList();
  }

  Widget _title(MPStyleScope scope, String title) => SliverToBoxAdapter(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        scope.metrics.gap,
        12 * scope.metrics.scale,
        scope.metrics.gap,
        4 * scope.metrics.scale,
      ),
      child: Text(
        title,
        style: TextStyle(
          color: scope.theme.onBarSoft,
          fontSize: scope.metrics.smallText,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget _grid(
    MPStyleScope scope,
    double width,
    List<MPPLATypeSubtype> symbols,
  ) => _tilesGrid(
    scope,
    width,
    count: symbols.length,
    tile: (int index, double tileWidth, double pictureSize) {
      final MPPLATypeSubtype symbol = symbols[index];

      return MPSymbolTile(
        key: ValueKey<String>(MPSymbolCatalog.idOf(symbol)),
        symbol: symbol,
        controller: widget.controller,
        width: tileWidth,
        pictureSize: pictureSize,
        isStarred: _isChoosingFavorites
            ? MPSymbolCatalog.isFavorite(symbol)
            : null,
        onTap: _isChoosingFavorites
            ? () => setState(() => MPSymbolCatalog.toggleFavorite(symbol))
            : () => _use(symbol),
      );
    },
  );

  /// The ones saved with their options. While the favorites are being
  /// chosen, a tap takes one out.
  Widget _savedGrid(MPStyleScope scope, double width) {
    final List<MPSavedSymbol> symbols = MPSavedSymbols.all;

    return _tilesGrid(
      scope,
      width,
      count: symbols.length,
      tile: (int index, double tileWidth, double pictureSize) {
        final MPSavedSymbol saved = symbols[index];

        return MPSymbolTile(
          key: ValueKey<String>(saved.key),
          symbol: saved.symbol,
          saved: saved,
          controller: widget.controller,
          width: tileWidth,
          pictureSize: pictureSize,
          isStarred: _isChoosingFavorites ? true : null,
          onTap: _isChoosingFavorites
              ? () => MPSavedSymbols.remove(saved)
              : () {
                  MPSymbolCatalog.useSaved(widget.controller, saved);
                  widget.onPicked?.call();
                },
        );
      },
    );
  }

  Widget _tilesGrid(
    MPStyleScope scope,
    double width, {
    required int count,
    required Widget Function(int index, double tileWidth, double pictureSize)
    tile,
  }) {
    final MPStyleMetrics metrics = scope.metrics;
    final double inner = width - (metrics.gap * 2);
    final int columns = (inner / (78 * metrics.scale)).floor().clamp(2, 12);
    final double pictureSize = (metrics.isTouch ? 40 : 34) * metrics.scale;

    /// The names grow with the text size of the system.
    final double textHeight =
        MediaQuery.textScalerOf(context).scale(11 * metrics.scale) * 1.12 * 2;

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: metrics.gap),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: pictureSize + textHeight + (12 * metrics.scale),
        ),
        itemCount: count,
        itemBuilder: (_, int index) =>
            tile(index, inner / columns, pictureSize),
      ),
    );
  }

  void _use(MPPLATypeSubtype symbol) {
    MPSymbolCatalog.use(widget.controller, symbol);
    widget.onPicked?.call();
  }

  void _run(MPStyleCommand command) {
    widget.onPicked?.call();
    widget.controller.activeFocusNode.requestFocus();
    command.onTap?.call();
  }

  void _pickFirst() {
    final List<MPPLATypeSubtype> symbols = _query.text.trim().isEmpty
        ? const <MPPLATypeSubtype>[]
        : MPSymbolCatalog.search(_query.text);

    if (symbols.isNotEmpty) {
      _use(symbols.first);
    } else if (_query.text.trim().isNotEmpty && _foundCommands.isNotEmpty) {
      _run(_foundCommands.first);
    }
  }
}

/// Opens [MPSymbolBrowser] over the drawing until something is picked.
Future<void> showMPSymbolBrowser(
  BuildContext context,
  TH2FileEditController controller, {
  bool isSearchFocused = false,
}) => showMPStylePanel(
  context,
  title: mpLocator.appLocalizations.interfaceStyleSymbols,
  isTall: true,
  builder: (BuildContext context) => MPSymbolBrowser(
    controller: controller,
    isSearchFocused: isSearchFocused,
    onPicked: () => Navigator.of(context).pop(),
  ),
);
