import 'package:flutter/widgets.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';

List<Widget> styleEditor(ModuleEdit edit) => edit.fields(
  stylePropsOf(
    edit.drawn
        .map((node) => node.styleKeys.toSet())
        .reduce((all, own) => all.intersection(own)),
  ),
);
