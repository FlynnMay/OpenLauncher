import 'package:flutter/widgets.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';
import 'package:openlauncher_editor/settings/dock_settings.dart';

List<Widget> overlayEditor(ModuleEdit edit) => [
  if (edit.single) ...dockFields(edit.shown, edit.onChanged),
  ...edit.fields(OverlayModule.behindFields),
];
