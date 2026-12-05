import 'package:meta/meta.dart';
import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/expressions/template_fill.dart';
import 'package:openlauncher_domain/json/shallow_equality.dart';
import 'package:openlauncher_domain/nodes/entity_json.dart';
import 'package:openlauncher_domain/nodes/node.dart';

/// Turns a source's rows into entities, from a pack's
/// `generators/<name>.json`: `{from, where, tables, entity}`. `entity` is
/// Entity JSON whose `{{row...}}` slots are filled from each row; other slots
/// (`self`, args) are left for when an action runs. `tables` are lookups the
/// slots read as `{{get(tables.sky, row.code)}}`.
@immutable
class Generator {
  const Generator({
    required this.from,
    required this.node,
    this.where,
    this.tables = const {},
  });

  static const maxNodes = 500;

  /// A source of the same pack, by name.
  final String from;

  /// Rows it does not hold for are skipped.
  final String? where;

  final Map<String, Object?> node;

  /// Table name -> key -> value.
  final Map<String, Object?> tables;

  static Generator? fromJson(Object? json) => switch (json) {
    {'from': final String from, 'entity': final Map<Object?, Object?> node}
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
    'entity': node,
  };

  /// Whether the entities it makes are called [id]: its entity's id has no
  /// slot, so it makes just that one.
  bool makes(String id) => node['id'] == id;

  /// One node per row it holds for, up to [maxNodes]; the first with an
  /// id is the one. `{{settings...}}` reads [settings], the pack's plain
  /// values, and each name in [params] the value its source was asked with,
  /// so a pack can have the user's prefix in its ids or labels.
  List<Node> nodesFrom(
    List<Object?> rows, {
    Map<String, Object?> settings = const {},
    Map<String, Object?> params = const {},
  }) {
    final made = <String, Node>{};
    for (final row in rows) {
      if (made.length == maxNodes) break;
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
      // A value with nothing to say is left out.
      if (json['data'] case final Map<String, Object?> data) {
        data.removeWhere((_, value) => value == null);
      }
      if (nodeFromEntityJson(json) case final node?) {
        made.putIfAbsent(node.id, () => node);
      }
    }
    return [...made.values];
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
