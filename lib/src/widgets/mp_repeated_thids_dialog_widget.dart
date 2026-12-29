// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/auxiliary/mp_repeated_thids_aux.dart';
import 'package:mapiah/src/auxiliary/mp_text_to_user.dart';
import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/types/mp_zoom_to_fit_type.dart';
import 'package:mapiah/src/elements/th2_file.dart';
import 'package:mapiah/src/elements/th_element.dart';
import 'package:mapiah/src/generated/i18n/app_localizations.dart';
import 'package:mapiah/src/state_machine/mp_th2_file_edit_state_machine/types/mp_button_type.dart';
import 'package:mapiah/src/widgets/mp_dialog_buttons_widget.dart';
import 'package:mapiah/src/widgets/mp_project_command_dialog_widget.dart';
import 'package:material_ui/material_ui.dart';

/// Lists the elements of a drawing that repeat an ID, with a new ID suggested
/// for all but the first of each one, and gives them the IDs chosen, as one
/// undo step. The dialog of _Fix repeated IDs…_.
class MPRepeatedTHIDsDialogWidget extends StatefulWidget {
  final TH2FileEditController th2FileEditController;

  const MPRepeatedTHIDsDialogWidget({
    super.key,
    required this.th2FileEditController,
  });

  static Future<void> show(
    BuildContext context, {
    required TH2FileEditController th2FileEditController,
  }) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) => MPRepeatedTHIDsDialogWidget(
        th2FileEditController: th2FileEditController,
      ),
    );
  }

  @override
  State<MPRepeatedTHIDsDialogWidget> createState() =>
      _MPRepeatedTHIDsDialogWidgetState();
}

class _MPRepeatedTHIDsDialogWidgetState
    extends State<MPRepeatedTHIDsDialogWidget> {
  late final TH2File _th2File = widget.th2FileEditController.th2File;

  late final List<({String thID, List<THElement> elements})> _groups =
      MPRepeatedTHIDsAux.find(_th2File);

  /// The text field of each element, by MPID.
  late final Map<int, TextEditingController> _idControllers =
      MPRepeatedTHIDsAux.suggestions(_th2File).map(
        (int mpID, String thID) => MapEntry<int, TextEditingController>(
          mpID,
          TextEditingController(text: thID),
        ),
      );

  @override
  void dispose() {
    for (final TextEditingController controller in _idControllers.values) {
      controller.dispose();
    }

    super.dispose();
  }

  Map<int, String> get _chosenTHIDs => _idControllers.map(
    (int mpID, TextEditingController controller) =>
        MapEntry<int, String>(mpID, controller.text.trim()),
  );

  void _fix() {
    widget.th2FileEditController.elementEditController.prepareFixRepeatedTHIDs(
      _chosenTHIDs,
    );
    Navigator.of(context).pop();
  }

  /// Closes the dialog and shows [element] in the drawing.
  void _show(THElement element) {
    final TH2FileEditController controller = widget.th2FileEditController;

    Navigator.of(context).pop();
    controller.stateController.onButtonPressed(MPButtonType.select);

    if (element is THScrap) {
      controller.setActiveScrap(element.mpID);
      controller.requestZoomToFit(MPZoomToFitType.scrap);

      return;
    }

    controller.setActiveScrapByChildElement(element);
    controller.selectionController.setSelectedElements(<THElement>[
      element,
    ], setState: true);
    controller.requestZoomToFit(MPZoomToFitType.selection);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations appLocalizations = MPLocator().appLocalizations;
    final ThemeData theme = Theme.of(context);
    final Map<int, MPRepeatedTHIDProblem> problems =
        MPRepeatedTHIDsAux.problems(_th2File, _chosenTHIDs);

    return MPProjectCommandDialogWidget(
      width: mpRenameNameDialogWidth,
      title: appLocalizations.repeatedIDsDialogTitle,
      cancelKey: const ValueKey<String>('MPRepeatedTHIDsDialogCancel'),
      actionButton: MPDialogButton(
        key: const ValueKey<String>('MPRepeatedTHIDsDialogFix'),
        label: appLocalizations.repeatedIDsFixAction,
        onPressed: problems.isEmpty ? _fix : null,
        role: MPDialogButtonRole.main,
        style: MPDialogButtonStyle.filled,
      ),
      children: <Widget>[
        const SizedBox(height: mpButtonSpace),
        Text(appLocalizations.repeatedIDsDialogHelp),
        for (final ({String thID, List<THElement> elements}) group
            in _groups) ...<Widget>[
          const SizedBox(height: mpButtonSpace * 2),
          Text(
            appLocalizations.repeatedIDsGroup(
              group.thID,
              group.elements.length,
            ),
            style: theme.textTheme.titleSmall,
          ),
          for (final THElement element in group.elements)
            _buildElement(appLocalizations, element, problems[element.mpID]),
        ],
      ],
    );
  }

  Widget _buildElement(
    AppLocalizations appLocalizations,
    THElement element,
    MPRepeatedTHIDProblem? problem,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: mpButtonSpace),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              key: ValueKey<String>('MPRepeatedTHIDsDialogID|${element.mpID}'),
              controller: _idControllers[element.mpID],
              decoration: InputDecoration(
                labelText: _labelOf(appLocalizations, element),
                errorText: switch (problem) {
                  null => null,
                  MPRepeatedTHIDProblem.invalid =>
                    appLocalizations.renameScrapInvalidID,
                  MPRepeatedTHIDProblem.taken =>
                    appLocalizations.repeatedIDsTaken,
                },
                errorMaxLines: mpFixStationErrorMaxLines,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          IconButton(
            key: ValueKey<String>('MPRepeatedTHIDsDialogShow|${element.mpID}'),
            icon: const Icon(Icons.center_focus_strong_outlined),
            tooltip: appLocalizations.repeatedIDsShow,
            onPressed: () => _show(element),
          ),
        ],
      ),
    );
  }

  /// What [element] is and, unless it is a scrap, the scrap it is in.
  String _labelOf(AppLocalizations appLocalizations, THElement element) {
    final String kind = MPTextToUser.getElementType(element.elementType);
    final String type = switch (element) {
      THPoint() => MPTextToUser.getPointTypeSubtypeFromPoint(element),
      THLine() => MPTextToUser.getLineTypeSubtypeFromLine(element),
      THArea() => MPTextToUser.getAreaTypeSubtypeFromArea(element),
      _ => '',
    };
    final String name = type.isEmpty ? kind : '$kind: $type';
    final THElement? parent = _th2File.tryElementByMPID(element.parentMPID);

    return (parent is THScrap)
        ? appLocalizations.repeatedIDsElementInScrap(name, parent.thID)
        : name;
  }
}
