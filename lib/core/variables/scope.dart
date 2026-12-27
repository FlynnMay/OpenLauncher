import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/node_data.dart';
import 'package:openlauncher/core/nodes/node_data_with.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/core/variables/node_reading.dart';
import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';

typedef Watch = T Function<T>(ProviderListenable<T> provider);

final runtimeVarsProvider =
    NotifierProvider<RuntimeVars, Map<String, Map<String, Object?>>>(
      RuntimeVars.new,
    );

class RuntimeVars extends Notifier<Map<String, Map<String, Object?>>> {
  @override
  Map<String, Map<String, Object?>> build() => const {};

  void set(String component, String name, Object? value) => state = {
    ...state,
    component: {...?state[component], name: value},
  };

  void clear(String component) {
    if (state.containsKey(component)) state = {...state}..remove(component);
  }
}

const readerKey = '#node';

Object? readTemplate(Watch watch, String template, Map<String, Object?> scope) {
  final parsed = Template.parse(template);
  final reader = switch (scope[readerKey]) {
    final String id => id,
    _ => null,
  };
  final values = {
    for (final root in parsed.roots)
      root: scope.containsKey(root)
          ? scope[root]
          : watch(nodeValueProvider((root: root, reader: reader))),
  };
  return parsed.evaluate((root) => values[root]);
}

bool isShown(
  Watch watch,
  Node node,
  Map<String, Prefab> prefabs,
  Map<String, Object?> outer,
) {
  final found = resolved(node, prefabs);
  final visible = found.visibleWhen;
  if (visible == null) return true;
  final scope = scopeOf(watch, found.id, found.vars, {
    ...outer,
    if (node.isInstance) 'instance': {'id': found.id, 'name': found.name},
  });
  return isTruthy(readTemplate(watch, visible, scope.own));
}

typedef Scope = ({
  Map<String, Object?> own,

  Map<String, Object?> inner,

  Map<String, Object?> public,
});

Scope scopeOf(
  Watch watch,
  String id,
  Variables variables,
  Map<String, Object?> outer,
) {
  final runtime = watch(
    runtimeVarsProvider.select((all) => all[id] ?? const <String, Object?>{}),
  );
  final own = {...outer, readerKey: id};
  final inner = {...outer, readerKey: id};
  final public = <String, Object?>{};
  for (final MapEntry(key: name, value: variable) in variables.entries) {
    if (variable.type == VarType.nodes) continue;
    final raw = runtime.containsKey(name)
        ? runtime[name]
        : variable.result((template) => readTemplate(watch, template, own));
    final value = switch (raw) {
      final String text
          when text.isNotEmpty && variable.type == VarType.entity =>
        _nodeGiven(watch, text, variable.args, own) ??
            watch(nodeDataProvider(text)) ??
            watch(componentDataProvider(text)) ??
            (variable.args.isEmpty ? raw : null),
      _ => raw,
    };
    own[name] = value;
    if (variable.access != NodeAccess.private) inner[name] = value;
    if (variable.access == NodeAccess.public) public[name] = value;
  }
  return (own: own, inner: inner, public: public);
}

Object? _nodeGiven(
  Watch watch,
  String id,
  Map<String, Object?> args,
  Map<String, Object?> scope,
) {
  final given = <String, Object?>{
    for (final MapEntry(:key, :value) in args.entries)
      if (_given(value is String ? readTemplate(watch, value, scope) : value))
        key: value is String ? readTemplate(watch, value, scope) : value,
  };
  if (given.isEmpty) return null;
  return watch(nodeDataWithProvider((id: id, args: jsonEncode(given)))) ??
      {'id': id};
}

bool _given(Object? value) =>
    value != null &&
    !(value is String && value.trim().isEmpty) &&
    !(value is Map && value.isEmpty);

Variables variablesOf(Node item, Map<String, Prefab> prefabs) =>
    resolved(item, prefabs).vars;

const openVar = 'open';

final componentDataProvider = Provider.autoDispose.family<Object?, String>((
  ref,
  id,
) {
  final saved = ref.watch(
    configProvider.select(
      (config) => config.value?.layout.all
          .where((component) => component.id == id)
          .firstOrNull,
    ),
  );
  if (saved == null) return null;
  final prefabs = ref.watch(prefabsProvider);
  final found = overlayForm(saved, prefabs) ?? saved;
  if (!found.isContainer) {
    final variables = variablesOf(found, prefabs);
    if (!variables.values.any((v) => v.access == NodeAccess.public)) {
      return null;
    }
    return scopeOf(ref.watch, id, variables, const {}).public;
  }
  final held = saved.ownContents;
  final label = switch (found.name) {
    '' => 'Layout',
    final title => title,
  };
  return {
    'text': label,
    'id': id,
    'label': label,
    'title': found.name,
    'count': held.length,
    'bare': held.isEmpty && found.data[NodePicture.icon] == null,
    if (found.isOverlay)
      openVar:
          ref.watch(runtimeVarsProvider.select((all) => all[id]?[openVar])) ==
          true,
    ...scopeOf(ref.watch, id, found.vars, const {}).public,
  };
});
