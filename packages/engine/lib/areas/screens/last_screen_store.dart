import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract interface class LastScreenStore {
  Future<String?> load();

  Future<void> save(String id);
}

final lastScreenStoreProvider = Provider<LastScreenStore>(
  (ref) => FileLastScreenStore(),
);

class FileLastScreenStore implements LastScreenStore {
  FileLastScreenStore({Future<Directory> Function()? dir})
    : _dir = dir ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _dir;

  Future<File> _file() async =>
      File(p.join((await _dir()).path, 'last_screen.txt'));

  @override
  Future<String?> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final id = (await file.readAsString()).trim();
      return id.isEmpty ? null : id;
    } on Object catch (error) {
      debugPrint('last_screen.txt unreadable, starting without: $error');
      return null;
    }
  }

  @override
  Future<void> save(String id) async {
    try {
      await (await _file()).writeAsString(id, flush: true);
    } on Object catch (error) {
      debugPrint('Could not keep the last screen: $error');
    }
  }
}

class MemoryLastScreenStore implements LastScreenStore {
  MemoryLastScreenStore([this._id]);

  String? _id;

  @override
  Future<String?> load() async => _id;

  @override
  Future<void> save(String id) async => _id = id;
}
