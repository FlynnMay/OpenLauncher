import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_editor/controls/tick_box.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';

List<Widget> layoutEditor(ModuleEdit edit) => [
  ...edit.fields(),
  if (edit.changeDocument case final changeDocument?
      when edit.single &&
          !edit.node.isInstance &&
          !edit.inPrefab &&
          !edit.inOverlay &&
          !edit.shown.isOverlay &&
          edit.parents.isNotEmpty)
    Consumer(
      builder: (context, ref, _) => TickBox(
        label: 'New apps go here',
        value: ref.watch(inboxProvider) == edit.node.id,
        onChanged: (here) {
          if (here) changeDocument((doc) => doc.setInbox(edit.node.id));
        },
      ),
    ),
];
