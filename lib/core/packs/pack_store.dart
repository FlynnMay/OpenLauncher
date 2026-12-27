import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/packs/icon_set.dart';
import 'package:openlauncher/core/packs/pack.dart';
import 'package:openlauncher/core/packs/pack_contents.dart';
import 'package:openlauncher/core/packs/pack_layout.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final packsDirProvider = FutureProvider<Directory>((ref) async {
  final support = await getApplicationSupportDirectory();
  return Directory(p.join(support.path, 'packs'));
});

final bundledPacksProvider = Provider<AssetBundle>((ref) => rootBundle);

final packStoreProvider = Provider<PackStore>((ref) {
  final store = PackStore(ref);
  ref.onDispose(store.dispose);
  return store;
});

const _picture = 'pack:';

bool isPackPicture(Object? value) =>
    value is String &&
    value.startsWith(_picture) &&
    value.contains('/images/', _picture.length);

final packPictureProvider = Provider<Future<String?> Function(String picture)>(
  (ref) => ref.watch(packStoreProvider).pictureAt,
);

class PackRefused implements Exception {
  const PackRefused(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

class PackStore with ChangeNotifier {
  PackStore(this._ref);

  static const maxZipBytes = 32 * 1024 * 1024;
  static const maxBytes = 64 * 1024 * 1024;

  static const _assets = 'assets/packs/';
  static const _manifests = ['pack.json', 'pack.jsonc'];

  static const _stamp = '.bundled';

  static final _fixed = RegExp(
    r'^(pack\.jsonc?|fonts/[A-Za-z0-9._-]+\.(ttf|otf)'
    r'|icons/[a-z0-9][a-z0-9_-]*\.jsonc?'
    r'|images/[a-z0-9][a-z0-9_-]*\.(svg|png|webp))$',
  );

  static bool _keeps(String path) =>
      _fixed.hasMatch(path) || PackContents.reads(path);

  final Ref _ref;

  Future<Set<String>>? _builtIn;

  Future<Directory> _dir() => _ref.read(packsDirProvider.future);

  Future<Set<String>> _unpackBundled() async {
    final bundle = _ref.read(bundledPacksProvider);
    final Map<Object?, Object?> index;
    try {
      index = decodeJson(
        await bundle.loadString('${_assets}index.json', cache: false),
        source: 'index.json',
      ) as Map;
    } on FlutterError {
      return const {};
    }
    final dir = await _dir();
    final ids = <String>{};
    for (final MapEntry(key: id as String, value: hash as String)
        in index.entries) {
      ids.add(id);
      final stamp = File(p.join(dir.path, id, _stamp));
      if (await stamp.exists() && await stamp.readAsString() == hash) continue;
      final zip = await bundle.load('$_assets$id.zip');
      await _unpack(Uint8List.sublistView(zip), ids, stamp: hash);
    }
    return ids;
  }

  Future<Pack?> _read(
    Directory folder,
    Set<String> builtIn,
    FieldLibrary library,
  ) async {
    final manifest = await _manifestIn(folder);
    if (manifest == null) return null;
    final Pack? pack;
    try {
      pack = Pack.fromJson(
        decodeJson(await manifest.readAsString(), source: manifest.path),
        library: library,
      );
    } on FormatException {
      return null;
    }
    if (pack == null || pack.id != p.basename(folder.path)) return null;
    var bytes = 0;
    final files = <String>[];
    await for (final entry in folder.list(recursive: true)) {
      if (entry is! File) continue;
      bytes += await entry.length();
      final path = p.posix.joinAll(
        p.split(p.relative(entry.path, from: folder.path)),
      );
      if (!_manifests.contains(path) && _keeps(path)) files.add(path);
    }
    return pack.copyWith(
      fields: _premadeOf(pack.id, library),
      builtIn: builtIn.contains(pack.id),
      bytes: bytes,
      files: files..sort(),
    );
  }

  static Map<String, FieldSpec> _premadeOf(String id, FieldLibrary library) => {
    for (final reference in library.premade.keys)
      if (reference.startsWith('$id:'))
        reference.substring(id.length + 1): ?FieldSpec.fromJson(
          {'type': reference},
          library: library,
          pack: id,
        ),
  };

  Future<File?> _manifestIn(Directory folder) async {
    for (final name in _manifests) {
      final file = File(p.join(folder.path, name));
      if (await file.exists()) return file;
    }
    return null;
  }

  static void _refuseTwins(Iterable<String> paths) {
    final seen = <String, String>{};
    for (final path in paths.where(isJsonPath)) {
      final twin = seen[withoutJsonExtension(path)];
      if (twin != null) {
        throw PackRefused(400, 'It has both $twin and $path');
      }
      seen[withoutJsonExtension(path)] = path;
    }
  }

  Future<List<Pack>> list() async =>
      _installed(await (_builtIn ??= _unpackBundled()));

  Future<List<Pack>> _installed(Set<String> builtIn) async {
    final dir = await _dir();
    if (!await dir.exists()) return const [];
    final folders = [
      await for (final entry in dir.list())
        if (entry is Directory && !p.basename(entry.path).startsWith('.'))
          entry,
    ];
    final library = await _libraryOf(folders);
    final packs = [
      for (final folder in folders) ?await _read(folder, builtIn, library),
    ];
    return packs
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<FieldLibrary> _libraryOf(List<Directory> folders) async {
    final premade = <String, Map<String, Object?>>{};
    for (final folder in folders) {
      premade.addAll(await _premadeIn(folder));
    }
    return FieldLibrary(premade);
  }

  Future<Map<String, Map<String, Object?>>> _premadeIn(Directory folder) async {
    final premade = <String, Map<String, Object?>>{};
    if (!await folder.exists()) return premade;
    await for (final file in folder.list(recursive: true)) {
      final path = p.posix.joinAll(
        p.split(p.relative(file.path, from: folder.path)),
      );
      final type = PackFile.of(path);
      if (file is! File || type?.type != PackType.field) continue;
      try {
        final json = decodeJson(await file.readAsString(), source: file.path);
        for (final item in type!.items(path, json)) {
          premade['${p.basename(folder.path)}:${item.name}'] = item.json;
        }
      } on FormatException {
        continue;
      }
    }
    return premade;
  }

  Future<String?> pathOf(String id, String path) async {
    if (!Pack.validId(id) || !_keeps(path)) return null;
    final file = File(p.joinAll([(await _dir()).path, id, ...path.split('/')]));
    return await file.exists() ? file.path : null;
  }

  Future<String?> pictureAt(String picture) async {
    if (!isPackPicture(picture)) return null;
    final at = picture.indexOf('/');
    return pathOf(
      picture.substring(_picture.length, at),
      picture.substring(at + 1),
    );
  }

  Future<Uint8List?> read(Pack pack, String path) async =>
      switch (await pathOf(pack.id, path)) {
        final path? => File(path).readAsBytes(),
        null => null,
      };

  static bool _isFont(Uint8List bytes) {
    if (bytes.length < 4) return false;
    final magic = String.fromCharCodes(bytes.take(4));
    return const {'\x00\x01\x00\x00', 'OTTO', 'true', 'ttcf'}.contains(magic);
  }

  Future<Pack> _unpack(
    Uint8List bytes,
    Set<String> builtIn, {
    String? stamp,
  }) async {
    final (:pack, :files) = await _checked(bytes, builtIn, stamp: stamp);
    final dir = await _dir();
    final fresh = Directory(p.join(dir.path, '.${pack.id}.new'));
    if (await fresh.exists()) await fresh.delete(recursive: true);
    for (final MapEntry(key: path, value: content) in files.entries) {
      final file = File(p.joinAll([fresh.path, ...path.split('/')]));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(content);
    }
    if (stamp != null) {
      await File(p.join(fresh.path, _stamp)).writeAsString(stamp);
    }
    final home = Directory(p.join(dir.path, pack.id));
    if (await home.exists()) await home.delete(recursive: true);
    await fresh.rename(home.path);
    return pack;
  }

  Future<({Pack pack, Map<String, Uint8List> files})> _checked(
    Uint8List bytes,
    Set<String> builtIn, {
    String? stamp,
  }) async {
    final files = <String, Uint8List>{};
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw const PackRefused(415, 'Not a zip file');
    }
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      String at(ArchiveFile file) =>
          p.posix.normalize(file.name.replaceAll(r'\', '/'));
      final manifests = [
        for (final file in archive)
          if (file.isFile && _manifests.contains(p.posix.basename(at(file))))
            at(file),
      ]..sort((a, b) => '/'.allMatches(a).length - '/'.allMatches(b).length);
      if (manifests.isEmpty) {
        throw const PackRefused(400, 'Not a pack: it has no pack.json');
      }
      final root = manifests.first.substring(
        0,
        manifests.first.length - p.posix.basename(manifests.first).length,
      );
      var total = 0;
      for (final file in archive) {
        if (!file.isFile || file.isSymbolicLink) continue;
        if (!at(file).startsWith(root)) continue;
        final path = at(file).substring(root.length);
        if (!_keeps(path)) continue;
        total += file.size;
        if (total > maxBytes) throw const PackRefused(413, 'Pack too large');
        files[path] = file.readBytes() ?? Uint8List(0);
      }
      if (files.values.fold(0, (sum, file) => sum + file.length) > maxBytes) {
        throw const PackRefused(413, 'Pack too large');
      }
    } on PackRefused {
      rethrow;
    } on Object {
      throw const PackRefused(415, 'Not a zip file');
    }

    _refuseTwins(files.keys);
    final manifest = _manifests.firstWhere(files.containsKey);
    final Pack? pack;
    try {
      pack = Pack.fromJson(
        decodeJson(utf8.decode(files[manifest]!), source: manifest),
      );
    } on FormatException catch (error) {
      throw PackRefused(400, error.message);
    }
    if (pack == null) {
      throw PackRefused(
        400,
        '$manifest needs an "id" of lower-case letters, digits, - or _',
      );
    }
    if (stamp == null && builtIn.contains(pack.id)) {
      throw PackRefused(409, '"${pack.id}" is built in');
    }
    final installed = await _installed(builtIn);
    final others = [
      for (final other in installed)
        if (other.id != pack.id) ...other.iconSets,
    ];
    for (final needed in pack.requires) {
      if (needed != pack.id &&
          !builtIn.contains(needed) &&
          !installed.any((other) => other.id == needed)) {
        throw PackRefused(409, 'It needs the pack "$needed" installed first');
      }
    }
    for (final MapEntry(key: path, value: content) in files.entries) {
      if (path.startsWith('fonts/') && !_isFont(content)) {
        throw PackRefused(415, '$path is not a TrueType or OpenType font');
      }
      if (!path.startsWith('icons/')) continue;
      final id = p.posix.basenameWithoutExtension(path);
      final IconSet? set;
      try {
        set = IconSet.fromJson(
          id,
          decodeJson(utf8.decode(content), source: path),
        );
      } on FormatException catch (error) {
        throw PackRefused(400, error.message);
      }
      if (set == null) {
        throw PackRefused(400, '$path needs a "font" and its "icons"');
      }
      if (!files.containsKey('fonts/${set.font}')) {
        throw PackRefused(400, '$path names a font the pack does not have');
      }
      if (others.contains(id)) {
        throw PackRefused(409, 'Another pack already has icons called "$id"');
      }
    }
    try {
      PackContents.parse(pack, {
        for (final MapEntry(key: path, value: content) in files.entries)
          if (PackContents.reads(path))
            path: utf8.decode(content, allowMalformed: true),
      });
    } on FormatException catch (error) {
      throw PackRefused(400, error.message);
    }

    return (pack: pack, files: files);
  }

  Future<Uint8List> _zipOf(Stream<List<int>> body) async {
    final zip = BytesBuilder(copy: false);
    await for (final chunk in body) {
      zip.add(chunk);
      if (zip.length > maxZipBytes) {
        throw const PackRefused(
          413,
          'File too large (${maxZipBytes ~/ (1024 * 1024)} MB max)',
        );
      }
    }
    return zip.takeBytes();
  }

  Future<Pack> install(Stream<List<int>> body) async {
    final zip = await _zipOf(body);
    final builtIn = await (_builtIn ??= _unpackBundled());
    final pack = await _unpack(zip, builtIn);
    notifyListeners();
    return pack;
  }

  Future<PackChange> inspect(Stream<List<int>> body) async {
    final zip = await _zipOf(body);
    final builtIn = await (_builtIn ??= _unpackBundled());
    final (:pack, files: _) = await _checked(zip, builtIn);
    final there = (await list()).where((one) => one.id == pack.id).firstOrNull;
    return PackChange(pack, there);
  }

  Future<Pack> removable(String id) async {
    final packs = await list();
    final pack = packs.where((pack) => pack.id == id).firstOrNull;
    if (pack == null) throw const PackRefused(404, 'No such pack');
    if (pack.builtIn) throw PackRefused(409, '"${pack.name}" is built in');
    final needing = packs.where((other) => other.requires.contains(id));
    if (needing.isNotEmpty) {
      throw PackRefused(409, '"${needing.first.name}" needs "${pack.name}"');
    }
    return pack;
  }

  Future<void> delete(String id) async {
    await removable(id);
    await Directory(p.join((await _dir()).path, id)).delete(recursive: true);
    notifyListeners();
  }
}

class PackChange {
  const PackChange(this.incoming, this.installed);

  final Pack incoming;
  final Pack? installed;

  String get type {
    final there = installed;
    if (there == null) return 'new';
    return switch (Pack.compareVersions(incoming.version, there.version)) {
      null => 'different',
      0 => 'same',
      < 0 => 'older',
      _ => 'newer',
    };
  }

  Map<String, Object?> toJson() => {
    'id': incoming.id,
    'name': incoming.name,
    'version': incoming.version,
    'change': type,
    if (installed case final there?) 'installedVersion': there.version,
  };
}
