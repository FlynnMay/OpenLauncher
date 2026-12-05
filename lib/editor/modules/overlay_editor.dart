import 'package:flutter/widgets.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/editor/modules/module_edit_context.dart';
import 'package:openlauncher/editor/settings/settings.dart';

/// Where it docks and its sizes, for one node at a time; then what it does
/// behind it.
List<Widget> overlayEditor(ModuleEdit edit) => [
  if (edit.single) ...dockFields(edit.shown, edit.onChanged),
  ...edit.fields(OverlayModule.behindFields),
];
