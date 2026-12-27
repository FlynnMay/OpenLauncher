import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';

extension type const Overrides._(Map<String, Json> _byId)
    implements Map<String, Json> {
  const Overrides([Map<String, Json> byId = const {}]) : this._(byId);

  factory Overrides.fromJson(Object? json) => Overrides({
    for (final MapEntry(:key, :value) in jsonStringKeyed(json).entries)
      if (value is Map<Object?, Object?>) key: value.cast(),
  });

  Json module(String id, String module) =>
      jsonObject(jsonObject(_byId[id]?['modules'])[module]);

  Map<String, Object?> variableValues(String id) =>
      const Node(id: '').overridden(_byId[id]).variableValues;

  Overrides withValues(
    String id,
    Map<String, Object?> values, {
    String? module,
  }) {
    final was = _byId[id] ?? const {};
    if (module == null) return _with(id, {...was, ...values});
    return _with(id, {
      ...was,
      'modules': _filled({
        ...jsonObject(was['modules']),
        module: {...this.module(id, module), ...values}
          ..removeWhere((_, value) => value == null),
      }),
    });
  }

  Overrides over(Overrides under) {
    var result = under;
    for (final MapEntry(key: id, value: set) in entries) {
      result = result.withValues(id, {...set}..remove('modules'));
      final modules = jsonObject(set['modules']);
      for (final MapEntry(key: module, :value) in modules.entries) {
        result = result.withValues(id, jsonObject(value), module: module);
      }
    }
    return result;
  }

  Overrides of(Iterable<String> ids) =>
      Overrides({for (final id in ids) id: ?_byId[id]});

  Overrides renamed(Map<String, String?> ids) => Overrides({
    for (final MapEntry(:key, :value) in entries)
      if (!ids.containsKey(key)) key: value else ?ids[key]: value,
  });

  Node appliedTo(Node root) => isEmpty
      ? root
      : root
            .overridden(_byId[root.id])
            .copyWith(children: root.children.map(appliedTo).toList());

  Overrides _with(String id, Json set) => Overrides({
    for (final MapEntry(:key, :value) in entries)
      if (key != id) key: value,
    if (_filled(set) case final kept when kept.isNotEmpty) id: kept,
  });

  static Json _filled(Json values) => {
    for (final MapEntry(:key, :value) in values.entries)
      if (value != null && !(value is Map && value.isEmpty)) key: value,
  };
}
