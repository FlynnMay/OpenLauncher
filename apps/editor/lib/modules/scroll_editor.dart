import 'package:flutter/material.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';

List<Widget> scrollEditor(ModuleEdit edit) => [
  ...edit.fields([
    for (final field in edit.type.fields)
      if (!scrollbarStyle.contains(field.key)) field,
  ]),
  if (edit.drawn.every((node) => node.scrollbar != null)) ...[
    const Padding(
      padding: EdgeInsets.only(top: 12, bottom: 4),
      child: Text('Scroll bar look'),
    ),
    ...edit.fields(stylePropsOf(scrollbarStyle)),
  ],
];
