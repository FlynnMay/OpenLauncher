import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/editor/editing/editing.dart';
import 'package:openlauncher/editor/modules/module_edit_context.dart';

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
