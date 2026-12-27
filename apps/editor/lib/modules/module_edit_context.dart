import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';

typedef ModuleEditor = List<Widget> Function(ModuleEdit edit);

class ModuleEdit {
  ModuleEdit({
    required this.type,
    required List<Node> nodes,
    required this.parents,
    required this.changeEach,
    this.changeDocument,
    this.prefabs = const {},
    this.inPrefab = false,
    this.exposable = false,
    this.inOverlay = false,
    this.scope = const {},
  }) : on = [
         for (final node in nodes) !resolved(node, prefabs).isOff(type.name),
       ],
       nodes = [for (final node in nodes) _switchedOn(node, type)],
       drawn = [
         for (final node in nodes) _switchedOn(resolved(node, prefabs), type),
       ];

  final ModuleType type;

  final List<Node> nodes, drawn;

  final List<bool> on;

  final List<Node> parents;

  final void Function(void Function(Handle node) how) changeEach;

  final void Function(void Function(Document doc) how)? changeDocument;

  final Map<String, Prefab> prefabs;

  final bool inPrefab;

  final bool exposable;

  final bool inOverlay;

  final Variables scope;

  Node get node => nodes.first;
  Node get shown => drawn.first;
  bool get single => nodes.length == 1;
  Set<String> get ids => {for (final node in nodes) node.id};

  late final ModuleValues values = {...?shown.modules[type.name]}
    ..remove(enabledKey);

  late final Set<String> mixed = {
    for (final key in {
      for (final node in drawn) ...?node.modules[type.name]?.keys,
    })
      if ({for (final node in drawn) jsonEncode(node.modules[type.name]?[key])}
              .length >
          1)
        key,
  };

  late final bool inherited =
      single &&
      node.isInstance &&
      !type.instanceOwned &&
      resolved(node.withModule(type.name, null), prefabs).added(type.name);

  late final Set<String> own = inherited
      ? ({...?node.modules[type.name]?.keys}..remove(enabledKey))
      : const {};

  void _each(void Function(Handle module) how) =>
      changeEach((node) => how(node.module(type.name)));

  void set(String key, Object? value) =>
      _each((module) => module.set(key, value));

  void revert(String key) => revertAll([key]);

  void revertAll(List<String> keys) =>
      _each((module) => keys.forEach(module.revert));

  void switchTo({required bool on}) =>
      _each((module) => module.switchModule(on: on));

  void remove() => _each((module) => module.removeModule());

  void add() => _each((module) => module.addModule());

  void onChanged(Node Function(Node node) how) =>
      changeEach((node) => node.change(how));

  List<Widget> fields([List<Field>? fields]) => ruleFields(
    options: fields ?? type.fields,
    json: values,
    mixed: mixed,
    marked: own,
    onRevert: revert,
    onChanged: set,
  );
}

Node _switchedOn(Node node, ModuleType type) =>
    node.isOff(type.name) ? node.withValue(type.name, enabledKey, null) : node;
