import 'dart:math';

import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/controls/shared.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';

List<Widget> sizingEditor(ModuleEdit edit) {
  final parents = edit.parents;
  if (parents.isEmpty ||
      !parents.every((parent) => parent.has(layoutModule.name)) ||
      edit.drawn.any((node) => node.isOverlay)) {
    return const [Text('Only a child of a node with a Layout is sized by it.')];
  }
  final nodes = edit.nodes;
  final now = {
    'w': [for (final node in nodes) node.w],
    'h': [for (final node in nodes) node.h],
    'x': [for (final node in nodes) node.x],
    'y': [for (final node in nodes) node.y],
    'flex': [for (final node in nodes) node.flex],
    'aspect': [for (final node in nodes) node.aspect],
  };
  void set(String key, Object? value) {
    edit.set(key, (value as num?)?.toDouble());
  }

  return [
    ...ruleFields(
      options: SizingModule.fieldsIn(
        parents,
        parents.map((parent) => parent.reach).reduce(min),
      ),
      json: {
        for (final MapEntry(:key, :value) in now.entries)
          key: ?shared<double?>(value),
      },
      mixed: {
        for (final MapEntry(:key, :value) in now.entries)
          if (value.toSet().length > 1) key,
      },
      onChanged: set,
    ),
  ];
}
