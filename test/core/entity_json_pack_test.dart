import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';

void main() {
  // Every entity the System pack writes, and the entities its generators
  // make, go through a node and come out as they were.
  Iterable<Map<String, Object?>> written() sync* {
    for (final file in Directory('packs/system').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      final json = jsonDecode(file.readAsStringSync());
      if (json is! Map<String, Object?>) continue;
      if (file.path.endsWith('entity.json')) yield json;
      final made = json['entity'];
      if (file.path.endsWith('generator.json') &&
          made is Map<String, Object?>) {
        yield made;
      }
    }
  }

  test('the System pack has entities to check', () {
    expect(written().length, greaterThan(6));
  });

  test('a node writes back the entity JSON it was read from', () {
    for (final json in written()) {
      final node = nodeFromEntityJson(json)!;
      expect(entityJsonOf(node), _filledIn(json), reason: '${json['id']}');
    }
  });
}

/// [json] with what a reader fills in for what it leaves out, and without
/// what it writes only when set.
Map<String, Object?> _filledIn(Map<String, Object?> json) {
  String? nonEmpty(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
  final id = json['id']! as String;
  final label = nonEmpty(json['label']) ?? id;
  final name = nonEmpty(json['name']) ?? label;
  final data = json['data'] as Map<String, Object?>? ?? const {};
  final actions = json['actions'] as Map<String, Object?>? ?? const {};
  return {
    'id': id,
    'category': nonEmpty(json['category']) ?? userCategory,
    'label': label,
    if (name != label) 'name': name,
    if (data.isNotEmpty) 'data': data,
    'source': ?NodeSource.fromJson(json['source'])?.toJson(),
    if (actions.isNotEmpty)
      'actions': {
        for (final MapEntry(:key, :value) in actions.entries)
          key: Action.fromJson(value)!.toJson(),
      },
    if (json['placed'] == true) 'placed': true,
  };
}
