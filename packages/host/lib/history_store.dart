import 'dart:convert';

import 'package:openlauncher_domain/save/migration.dart';
import 'package:openlauncher_host/json_file.dart';

abstract interface class HistoryStore {
  Future<Object?> load();
  Future<void> save(Object? history);
}

class FileHistoryStore implements HistoryStore {
  FileHistoryStore(Folder folder)
    : _file = JsonFile(folder, 'command_history.json');

  final JsonFile _file;

  @override
  Future<Object?> load() async => switch (await _file.read()) {
    {'v': saveVersion, 'history': final Object history} => history,
    _ => null,
  };

  @override
  Future<void> save(Object? history) =>
      _file.write({'v': saveVersion, 'history': history});
}

class MemoryHistoryStore implements HistoryStore {
  Object? _history;

  @override
  Future<Object?> load() async => _history;

  @override
  Future<void> save(Object? history) async =>
      _history = jsonDecode(jsonEncode(history));
}
