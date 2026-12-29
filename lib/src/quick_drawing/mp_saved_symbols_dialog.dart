// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:mapiah/main.dart';
import 'package:mapiah/src/auxiliary/mp_painter_aux.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/elements/types/mp_pla_type_subtype.dart';
import 'package:mapiah/src/elements/types/th_area_type.dart';
import 'package:mapiah/src/elements/types/th_line_type.dart';
import 'package:mapiah/src/elements/types/th_point_type.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/painters/th2_element_type_icon_painter.dart';
import 'package:mapiah/src/quick_drawing/mp_saved_symbols.dart';
import 'package:material_ui/material_ui.dart';

/// Saves the selected element's symbol and options, and says so.
void saveSelectedMPSymbol(
  BuildContext context,
  TH2FileEditController controller,
) {
  final MPSavedSymbol? saved = MPSavedSymbols.ofSelection(controller);

  if (saved == null) {
    return;
  }
  MPSavedSymbols.add(saved);
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          mpLocator.appLocalizations.quickDrawingSavedSymbolDone(saved.name),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
}

/// Lets the user draw with a saved symbol, or forget it.
Future<void> showMPSavedSymbols(
  BuildContext context,
  TH2FileEditController controller,
) => showDialog<void>(
  context: context,
  builder: (_) => MPSavedSymbolsDialog(controller: controller),
);

class MPSavedSymbolsDialog extends StatelessWidget {
  static const double _width = 360;

  final TH2FileEditController controller;

  const MPSavedSymbolsDialog({required this.controller, super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = mpLocator.appLocalizations;

    return AlertDialog(
      title: Text(texts.quickDrawingSavedSymbols),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: _width,
        child: Observer(
          builder: (_) {
            final List<MPSavedSymbol> symbols = MPSavedSymbols.all;
            final MPSavedSymbol? selected = MPSavedSymbols.ofSelection(
              controller,
            );

            return ListView(
              shrinkWrap: true,
              children: <Widget>[
                if ((selected != null) && !symbols.contains(selected))
                  ListTile(
                    leading: const Icon(Icons.bookmark_add_outlined),
                    title: Text(texts.quickDrawingSavedSymbolSave),
                    subtitle: Text(selected.name),
                    onTap: () => MPSavedSymbols.add(selected),
                  ),
                if (symbols.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    child: Text(texts.quickDrawingSavedSymbolsEmpty),
                  ),
                for (final MPSavedSymbol saved in symbols)
                  ListTile(
                    key: ValueKey<String>('MPSavedSymbol|${saved.key}'),
                    leading: MPSavedSymbolPicture(
                      saved: saved,
                      controller: controller,
                    ),
                    title: Text(saved.name),
                    subtitle: saved.options.isEmpty
                        ? null
                        : Text(
                            saved.longOptions,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                    onTap: () {
                      Navigator.of(context).pop();
                      MPSavedSymbols.use(controller, saved);
                    },
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: texts.quickDrawingSavedSymbolRemove,
                      onPressed: () => MPSavedSymbols.remove(saved),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(texts.buttonClose),
        ),
      ],
    );
  }
}

/// The symbol as the drawing shows it, without its options.
class MPSavedSymbolPicture extends StatelessWidget {
  static const double _size = 32;

  final MPSavedSymbol saved;
  final TH2FileEditController controller;

  const MPSavedSymbolPicture({
    required this.saved,
    required this.controller,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final MPPLATypeSubtype symbol = saved.symbol;
    final ThemeData theme = Theme.of(context);
    final Enum type = switch (symbol.pla) {
      MPPLAType.point => THPointType.values.byName(symbol.type),
      MPPLAType.line => THLineType.values.byName(symbol.type),
      MPPLAType.area => THAreaType.values.byName(symbol.type),
    };

    return SizedBox.square(
      dimension: _size,
      child: FittedBox(
        child: CustomPaint(
          size: const Size.square(mpTH2ElementTypeIconSize),
          painter: TH2ElementTypeIconPainter(
            previewKey: TH2ElementTypePreviewKey(
              kind: saved.elementType,
              type: type,
              subtype: (symbol.hasSubtype && (symbol.pla != MPPLAType.area))
                  ? symbol.subtype
                  : mpNoSubtypeID,
              visualizationMethod:
                  mpLocator.mpSettingsController.tH2EditVisualizationMethod,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              outlineColor: theme.colorScheme.outline,
              interiorColor: MPPainterAux.canvasInteriorColor(
                theme.brightness,
                mpLocator.mpSettingsController.tH2EditVisualizationMethod,
              ),
            ),
            visualController: controller.visualController,
            cache: mpLocator.th2ElementTypePreviewCache,
          ),
        ),
      ),
    );
  }
}
