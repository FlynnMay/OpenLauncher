import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';
import 'package:openlauncher_editor/settings/variables_settings.dart';

List<Widget> variablesEditor(ModuleEdit edit) {
  if (!edit.single) {
    return const [Text('Select one to change its variables.')];
  }
  final node = edit.node;
  final declared =
      edit.prefabs[node.prefab]?.root.vars ?? const <String, Variable>{};
  final fielded = node.isInstance
      ? InstanceVariables.shown(declared, node.vars)
      : const <String>{};
  Node withVariables(Node node, Variables vars) =>
      node.withModule(variablesModule.name, variablesToJson(vars));
  return [
    if (node.isInstance && declared.isNotEmpty)
      InstanceVariables(
        declared: declared,
        own: node.vars,
        onChanged: (vars) =>
            edit.onChanged((node) => withVariables(node, vars)),
      ),
    VariablesSettings(
      variables: {
        for (final MapEntry(key: name, :value) in node.vars.entries)
          if (!fielded.contains(name)) name: value,
      },
      note: node.isInstance
          ? 'Its own, besides the prefab\'s. One named as a prefab variable '
                'overrides it.'
          : null,
      exposable: edit.exposable,
      onChanged: (vars) => edit.onChanged(
        (node) => withVariables(node, {
          for (final MapEntry(key: name, :value) in node.vars.entries)
            if (fielded.contains(name)) name: value,
          ...vars,
        }),
      ),
    ),
  ];
}
