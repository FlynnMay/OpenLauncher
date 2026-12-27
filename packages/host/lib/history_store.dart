import 'dart:convert';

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
  Future<Object?> load() => _file.read();

  @override
  Future<void> save(Object? history) => _file.write(history);
}

class MemoryHistoryStore implements HistoryStore {
  Object? _history;

  @override
  Future<Object?> load() async => _history;

  @override
  Future<void> save(Object? history) async =>
      _history = jsonDecode(jsonEncode(history));
}
