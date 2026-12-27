import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_testing/host.dart';

void main() {
  test('undo history of another save version is left behind', () async {
    final folder = await Directory.systemTemp.createTemp('history');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/command_history.json');
    final store = FileHistoryStore(() async => folder);

    await store.save({'past': []});
    expect(await store.load(), {'past': []});

    for (final old in [
      {'past': []},
      {
        'v': 3,
        'history': {'past': []},
      },
    ]) {
      await file.writeAsString(jsonEncode(old));
      expect(await store.load(), isNull);
    }
  });
}
