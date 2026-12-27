import 'package:flutter/foundation.dart';
import 'package:openlauncher_domain/packs/pack_type.dart';

export 'package:openlauncher_domain/packs/pack_type.dart';

@immutable
class PackItem {
  const PackItem(this.name, this.json, this.where);

  final String name;
  final Map<String, Object?> json;

  final String where;
}

@immutable
class PackFile {
  const PackFile(this.feature, this.type, [this.name]);

  final String feature;
  final PackType type;

  final String? name;

  static const _word = r'[a-z0-9][a-z0-9_-]*';

  static final _flat = RegExp('^($_word)/([a-z]+)\\.jsonc?\$');
  static final _inFolder = RegExp('^($_word)/([a-z]+)/($_word)\\.jsonc?\$');
  static final _defs = RegExp('^($_word)/defs\\.jsonc?\$');

  static const reservedFolders = {'fonts', 'icons', 'images'};

  static const oldFolders = {
    'entities',
    'fields',
    'sources',
    'generators',
    'prefabs',
    'screens',
  };

  static PackFile? of(String path) {
    final match = _flat.firstMatch(path) ?? _inFolder.firstMatch(path);
    if (match == null) return null;
    final feature = match[1]!;
    if (reservedFolders.contains(feature) || oldFolders.contains(feature)) {
      return null;
    }
    final type = PackType.values.where((type) => type.name == match[2]);
    if (type.isEmpty) return null;
    return PackFile(
      feature,
      type.first,
      match.groupCount > 2 ? match[3] : null,
    );
  }

  static String? defsFeatureOf(String path) => _defs.firstMatch(path)?[1];

  static bool isPackDefs(String path) =>
      path == 'defs.json' || path == 'defs.jsonc';

  static bool isEntity(String path) =>
      _flat.firstMatch(path)?[2] == 'entity' ||
      _inFolder.firstMatch(path)?[2] == 'entity';

  static bool isOld(String path) =>
      oldFolders.contains(path.split('/').first) && path.contains('/');

  List<PackItem> items(String path, Object? json) {
    if (json is! Map<Object?, Object?>) {
      throw FormatException('$path needs an object');
    }
    final one = {
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String) key: value,
    };
    final several =
        one.isNotEmpty &&
        one.values.every((value) => value is Map) &&
        !type.ownKeys.any(one.containsKey);
    if (!several) return [PackItem(name ?? feature, one, path)];
    return [
      for (final MapEntry(:key, :value) in one.entries)
        PackItem(key, {
          for (final MapEntry(key: inner, :value) in (value as Map).entries)
            if (inner is String) inner: value,
        }, '$path#/$key'),
    ];
  }
}
