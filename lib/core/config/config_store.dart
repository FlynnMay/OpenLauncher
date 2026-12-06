import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/launcher_config.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:openlauncher_domain/save/migration.dart';
import 'package:openlauncher_domain/save/save_json.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract class ConfigStore {
  Future<LauncherConfig> load();
  Future<void> save(LauncherConfig config);
}

final startingLayoutProvider = FutureProvider<({String? id, Layout layout})>((
  ref,
) async {
  try {
    for (final pack in await ref.watch(packContentsProvider.future)) {
      if (pack.starting case final layout?) {
        return (id: pack.start, layout: layout);
      }
    }
  } on Object catch (error) {
    debugPrint('Packs unreadable, starting from a blank layout: $error');
  }
  return (id: null, layout: Layout.blank());
});

final configStoreProvider = Provider<ConfigStore>(
  (ref) => FileConfigStore(
    startingLayout: () async =>
        (await ref.read(startingLayoutProvider.future)).layout,
  ),
);

class FileConfigStore implements ConfigStore {
  FileConfigStore({this.startingLayout, Future<Directory> Function()? dir})
    : _directory = dir ?? getApplicationSupportDirectory;

  final Future<Layout> Function()? startingLayout;
  final Future<Directory> Function() _directory;
  final _lastWritten = <String, String>{};

  static String _fileName(String id) => '${Uri.encodeComponent(id)}.json';

  @override
  Future<LauncherConfig> load() async {
    final config = await _read();
    if (config.ownLayout || startingLayout == null) return config;
    return config.copyWith(layout: await startingLayout!(), ownLayout: false);
  }

  @override
  Future<void> save(LauncherConfig config) async {
    final folder = await _folder();
    final written = <String>{};
    Future<void> write(String path, Object? json) async {
      final file = File(p.join(folder.path, path));
      written.add(file.path);
      await _writeIfChanged(file, json);
    }

    var json = config.toJson();
    for (final (:path, folder: listFolder) in _partsOf(json)) {
      if (_at(json, path) case final List<Object?> listed) {
        json = _with(json, path, await _writeParts(listFolder, listed, write));
      }
    }
    for (final (:path, :file) in _wholes) {
      if (_at(json, path) case final whole?) {
        await write(file, whole);
        json = _without(json, path);
      }
    }
    for (final MapEntry(key: id, value: client) in _clientsOf(json).entries) {
      await write(p.join(id, _clientFile), client);
    }
    await write(_file, without(json, {_clients}));
    await _removeUnwritten(folder, written);
  }

  /// Laid out as a pack is: `config.json` for the whole, a folder per
  /// feature (the library, each client), a file or a folder per type.
  static const _folderName = 'config';
  static const _file = 'config.json';
  static const _clients = 'clients';

  /// A feature folder holding one is a client.
  static const _clientFile = 'client.json';

  /// What is kept whole in a file of its own, named for its type.
  static const _wholes = <_Whole>[
    (path: ['library', 'overrides'], file: 'library/override.json'),
  ];

  /// The library's lists, each in a folder named for its type.
  static const _libraryTypes = {'nodes': 'node', 'prefabs': 'prefab'};

  /// The lists in [json] kept a file per item, and their folders: the
  /// library's, and each client's screens in the client's own folder.
  static List<_Part> _partsOf(Json json) => [
    for (final MapEntry(key: list, value: type) in _libraryTypes.entries)
      (path: ['library', list], folder: p.join('library', type)),
    for (final client in _clientsOf(json).keys)
      (path: [_clients, client, 'screens'], folder: p.join(client, 'screen')),
  ];

  static Json _clientsOf(Json json) => jsonObject(json[_clients]);

  /// What 0.2.0 and older wrote beside the folder, read once and then taken
  /// away.
  static const _oldParts = <_Part>[
    (path: ['layout', 'screens'], folder: 'screens'),
    (path: ['prefabs'], folder: 'prefabs'),
    (path: ['entities'], folder: 'entities'),
  ];

  Future<Directory> _folder() async =>
      Directory(p.join((await _directory()).path, _folderName));

  Future<LauncherConfig> _read() async {
    final directory = await _directory();
    final folder = await _folder();
    final file = File(p.join(folder.path, _file));
    if (await file.exists()) {
      return _readFile(file, directory, (json) => _withFilesRead(json, folder));
    }
    final old = File(p.join(directory.path, _file));
    if (!await old.exists()) return LauncherConfig();
    final config = await _readFile(
      old,
      directory,
      (json) => _withPartsRead(json, directory, _oldParts),
    );
    if (await file.exists()) await _removeOldFiles(directory);
    return config;
  }

  /// [file] with [withParts] read, brought up to date and saved again if it
  /// was older; a copy of it as it was is kept in [directory].
  Future<LauncherConfig> _readFile(
    File file,
    Directory directory,
    Future<Json> Function(Json json) withParts,
  ) async {
    final Json json;
    try {
      json = await withParts(
        decodeJson(await file.readAsString(), source: file.path) as Json,
      );
    } on Object catch (error) {
      return _defaultsKeeping(file, error);
    }
    final version = versionOf(json);
    Future<void> keepCopy() =>
        File(p.join(directory.path, 'config.v$version.json'))
            .writeAsString(jsonEncode(json));
    if (isNewer(json)) {
      await keepCopy();
      return LauncherConfig();
    }
    try {
      final config = LauncherConfig.fromJson(json);
      if (version < saveVersion) {
        await keepCopy();
        await save(config);
      }
      return config;
    } on Object catch (error) {
      return _defaultsKeeping(file, error);
    }
  }

  /// [json] with the files of [folder] read into it: what is kept whole,
  /// each client's file, and every list's items.
  Future<Json> _withFilesRead(Json json, Directory folder) async {
    var read = json;
    for (final (:path, :file) in _wholes) {
      final whole = File(p.join(folder.path, file));
      if (await whole.exists()) {
        read = _with(read, path, await _readWhole(whole));
      }
    }
    final clients = {
      for (final client in await _clientFolders(folder))
        p.basename(client.path): await _readWhole(
          File(p.join(client.path, _clientFile)),
        ),
    };
    if (clients.isNotEmpty) read = {...read, _clients: clients};
    return _withPartsRead(read, folder, _partsOf(read));
  }

  static Future<List<Directory>> _clientFolders(Directory folder) => folder
      .list()
      .where(
        (entry) =>
            entry is Directory &&
            File(p.join(entry.path, _clientFile)).existsSync(),
      )
      .cast<Directory>()
      .toList();

  /// A file holding a whole part, such as a client's. One that cannot be
  /// read fails the whole save, as `config.json` does; a copy is kept.
  static Future<Object?> _readWhole(File file) async {
    try {
      return decodeJson(await file.readAsString(), source: file.path);
    } on Object {
      await _keepCorrupt(file);
      rethrow;
    }
  }

  Future<void> _removeOldFiles(Directory directory) async {
    await File(p.join(directory.path, _file)).delete();
    for (final (folder: old, path: _) in _oldParts) {
      final folder = Directory(p.join(directory.path, old));
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  }

  Future<LauncherConfig> _defaultsKeeping(File unreadable, Object error) async {
    debugPrint(
      '${p.basename(unreadable.path)} unreadable, using defaults: '
      '$error',
    );
    await _keepCorrupt(unreadable);
    return LauncherConfig();
  }

  static Future<void> _keepCorrupt(File file) =>
      file.copy('${file.path}.corrupt');

  Future<Json> _withPartsRead(
    Json json,
    Directory directory,
    List<_Part> parts,
  ) async {
    var read = json;
    for (final (:path, :folder) in parts) {
      if (_at(read, path) case final List<Object?> listed) {
        read = _with(read, path, await _readParts(directory, folder, listed));
      }
    }
    return read;
  }

  /// What [path] leads to in [json], if anything.
  static Object? _at(Json json, List<String> path) => path.fold<Object?>(
    json,
    (at, key) => at is Map<Object?, Object?> ? at[key] : null,
  );

  /// [json] without what is at [path], the maps on the way copied.
  static Json _without(Json json, List<String> path) {
    final [key, ...rest] = path;
    if (rest.isEmpty) return without(json, {key});
    return {...json, key: _without(jsonObject(json[key]), rest)};
  }

  /// [json] with [value] at [path], the maps on the way copied.
  static Json _with(Json json, List<String> path, Object? value) {
    final [key, ...rest] = path;
    return {
      ...json,
      key: rest.isEmpty ? value : _with(jsonObject(json[key]), rest, value),
    };
  }

  Future<List<Object?>> _readParts(
    Directory directory,
    String folder,
    List<Object?> parts,
  ) async => [
    for (final part in parts)
      // A save from before 0.2.0 may hold one in place.
      if (part is String) ?await _readPart(directory, folder, part) else part,
  ];

  Future<Object?> _readPart(
    Directory directory,
    String folder,
    String id,
  ) async {
    final file = File(p.join(directory.path, folder, _fileName(id)));
    try {
      return decodeJson(await file.readAsString(), source: file.path);
    } on Object catch (error) {
      debugPrint('$folder/${_fileName(id)} unreadable, left out: $error');
      if (await file.exists()) await _keepCorrupt(file);
      return null;
    }
  }

  /// The ids of [parts], each written to its file in [folder].
  Future<List<String>> _writeParts(
    String folder,
    List<Object?> parts,
    _Write write,
  ) async {
    final ids = <String>[];
    for (final part in parts) {
      if (part case {'id': final String id}) {
        ids.add(id);
        await write(p.join(folder, _fileName(id)), part);
      }
    }
    return ids;
  }

  /// Takes away the files in [folder] a save did not write.
  Future<void> _removeUnwritten(Directory folder, Set<String> written) async {
    final stale = await folder
        .list(recursive: true)
        .where(
          (entry) =>
              entry is File &&
              entry.path.endsWith('.json') &&
              !written.contains(entry.path),
        )
        .toList();
    for (final file in stale) {
      await file.delete();
      _lastWritten.remove(file.path);
    }
  }

  Future<void> _writeIfChanged(File file, Object? json) async {
    final text = jsonEncode(json);
    if (_lastWritten[file.path] == text) return;
    await _writeWholeOrNothing(file, text);
    _lastWritten[file.path] = text;
  }

  static Future<void> _writeWholeOrNothing(File file, String text) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(text, flush: true);
    await temporary.rename(file.path);
  }
}

/// A list in the save kept a file per item, in [folder].
typedef _Part = ({List<String> path, String folder});

/// A part of the save kept whole in [file].
typedef _Whole = ({List<String> path, String file});

/// Writes [json] to [path] in the save's folder.
typedef _Write = Future<void> Function(String path, Object? json);

class MemoryConfigStore implements ConfigStore {
  MemoryConfigStore([LauncherConfig? config])
    : config = config ?? LauncherConfig();

  LauncherConfig config;

  @override
  Future<LauncherConfig> load() async => config;

  @override
  Future<void> save(LauncherConfig config) async => this.config = config;
}
