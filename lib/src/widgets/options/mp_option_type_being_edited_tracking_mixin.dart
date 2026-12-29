// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/controllers/th2_file_edit_controller.dart';
import 'package:mapiah/src/controllers/th2_file_edit_option_edit_controller.dart';
import 'package:material_ui/material_ui.dart';

mixin MPOptionTypeBeingEditedTrackingMixin<T extends StatefulWidget>
    on State<T> {
  /// The widgets that use this mixin all have these two fields, but no common
  /// type that declares them.
  TH2FileEditController get _th2FileEditController =>
      (widget as dynamic).th2FileEditController as TH2FileEditController;

  MPOptionInfo get _optionInfo =>
      (widget as dynamic).optionInfo as MPOptionInfo;

  @override
  @mustCallSuper
  void initState() {
    super.initState();

    _th2FileEditController.elementEditController
        .setCommandOptionTypeBeingEdited(_optionInfo.type);
  }

  @override
  @mustCallSuper
  void dispose() {
    _th2FileEditController.elementEditController
        .setCommandOptionTypeBeingEdited(null);

    super.dispose();
  }
}
