import 'package:meta/meta.dart';
import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/expressions/template_fill.dart';
import 'package:openlauncher_domain/json/shallow_equality.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';

@immutable
class Generator {
  const Generator({
    required this.from,
    required this.node,
    this.where,
    this.tables = const {},
  });

  static const maxNodes = 500;

  final String from;

  final String? where;

  final Map<String, Object?> node;

  final Map<String, Object?> tables;

  static Generator? fromJson(Object? json) => switch (json) {
    {'from': final String from, 'node': final Map<Object?, Object?> node}
        when from.isNotEmpty =>
      Generator(
        from: from,
        where: switch (json['where']) {
          final String where when where.trim().isNotEmpty => where,
          _ => null,
        },
        node: {
          for (final MapEntry(:key, :value) in node.entries)
            if (key is String) key: value,
        },
        tables: switch (json['tables']) {
          final Map<Object?, Object?> tables => {
            for (final MapEntry(:key, :value) in tables.entries)
              if (key is String) key: value,
          },
          _ => const {},
        },
      ),
    _ => null,
  };

  Map<String, Object?> toJson() => {
    'from': from,
    'where': ?where,
    if (tables.isNotEmpty) 'tables': tables,
    'node': node,
  };

  bool makes(String id) => node['id'] == id;

  List<Node> nodesFrom(
    List<Object?> rows, {
    Map<String, Object?> settings = const {},
    Map<String, Object?> params = const {},
  }) {
    final byId = <String, Node>{};
    for (final row in rows) {
      if (byId.length == maxNodes) break;
      Object? lookup(String root) => switch (root) {
        'row' => row,
        'settings' => settings,
        'tables' => tables,
        _ => params[root],
      };
      if (where case final where?
          when !isTruthy(Template.parse(where).evaluate(lookup))) {
        continue;
      }
      final json = fillSlots(node, {
        'row',
        'settings',
        'tables',
        ...params.keys,
      }, lookup) as Map<String, Object?>;
      final made = Node.fromJson(_withoutEmptyVariables(json));
      if (made.id.isNotEmpty) byId.putIfAbsent(made.id, made.withDeviceName);
    }
    return [...byId.values];
  }

  @override
  bool operator ==(Object other) =>
      other is Generator &&
      other.from == from &&
      other.where == where &&
      mapsEqual(other.node, node) &&
      mapsEqual(other.tables, tables);

  @override
  int get hashCode => Object.hash(from, where);
}

Map<String, Object?> _withoutEmptyVariables(Map<String, Object?> json) {
  if (json['modules'] case {
    'variables': final Map<String, Object?> variables,
  }) {
    variables.removeWhere(
      (_, variable) =>
          variable == null || variable is Map && variable['value'] == null,
    );
  }
  return json;
}
