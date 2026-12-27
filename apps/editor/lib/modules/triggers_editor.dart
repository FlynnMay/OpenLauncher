import 'package:flutter/material.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';
import 'package:openlauncher_editor/settings/trigger_settings.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

List<Widget> triggersEditor(ModuleEdit edit) {
  if (!edit.single) {
    return const [Text('Select one to change what it does.')];
  }
  final node = edit.node;
  return [
    TriggerSettings(
      set: node.on,
      defaults: {...?edit.prefabs[node.prefab]?.on},
      scope: {...edit.scope, ...variablesOf(node, edit.prefabs)},
      triggers: [
        Trigger.press,
        Trigger.hold,
        Trigger.focus,
        Trigger.blur,
        if (edit.shown.isOverlay) ...[Trigger.reveal, Trigger.hide],
      ],
      onChanged: (on) => edit.onChanged((node) => withPressable(node, on)),
    ),
  ];
}
