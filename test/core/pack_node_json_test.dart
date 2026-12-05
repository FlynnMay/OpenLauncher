import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';

void main() {
  // Every node the System pack writes, and the node its generators make, in
  // the shape a node reads and writes back.
  Iterable<Map<String, Object?>> written() sync* {
    for (final file in Directory('packs/system').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      final json = jsonDecode(file.readAsStringSync());
      if (json is! Map<String, Object?>) continue;
      if (file.path.endsWith('node.json')) yield {...json}..remove(r'$schema');
      if (!file.path.endsWith('generator.json')) continue;
      if (json['node'] case final Map<String, Object?> made) yield made;
    }
  }

  test('the System pack has nodes to check', () {
    expect(written().length, greaterThan(6));
  });

  test('a pack node is written as a node writes itself', () {
    for (final json in written()) {
      expect(Node.fromJson(json).toJson(), json, reason: '${json['id']}');
    }
  });
}
