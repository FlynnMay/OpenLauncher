import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_engine/areas/areas.dart';

void main() {
  test('every address a pack reads from the launcher is registered', () {
    final named = _packJsonFiles().expand(_launcherAddressesIn).toSet();
    expect(named, isNotEmpty);
    expect(
      named.difference({for (final area in allAreas) ...area.sources.keys}),
      isEmpty,
    );
  });
}

Iterable<File> _packJsonFiles() =>
    Directory('packs')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'));

Iterable<String> _launcherAddressesIn(File file) {
  final json = jsonDecode(file.readAsStringSync());
  if (json is! Map) return const [];
  return [json['source'], json['url']]
      .whereType<String>()
      .map(Uri.tryParse)
      .whereType<Uri>()
      .where((uri) => uri.isScheme('os') || uri.isScheme('launcher'))
      .map((uri) => '${uri.scheme}://${uri.host}');
}
