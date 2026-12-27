import 'package:meta/meta.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';

@immutable
class Packs {
  const Packs([this.all = const []]);

  static Future<Packs> read(
    List<Pack> installed,
    Future<String?> Function(Pack pack, String path) textAt,
  ) async => Packs(
    await Future.wait([for (final pack in installed) _read(pack, textAt)]),
  );

  final List<Pack> all;

  Pack? find(String? id) => all.where((pack) => pack.id == id).firstOrNull;

  Pack? ownerOf(String? nodeId) => find(idIn(nodeId));

  static String? idIn(String? nodeId) => nodeId != null && nodeId.contains(':')
      ? nodeId.substring(0, nodeId.indexOf(':'))
      : null;

  Pack? withIconSet(String id) =>
      all.where((pack) => pack.iconSets.contains(id)).firstOrNull;

  Pack? get starting => all.where((pack) => pack.starting != null).firstOrNull;

  Map<String, String> get categories {
    final named = <String, String>{};
    for (final pack in all) {
      pack.categories.forEach((id, name) => named.putIfAbsent(id, () => name));
    }
    return named;
  }

  Map<String, Prefab> get prefabs => {
    for (final prefab in all.expand((pack) => pack.prefabs)) prefab.id: prefab,
  };

  Map<String, FieldSpec> get fields => {
    for (final pack in all)
      for (final MapEntry(:key, :value) in pack.fields.entries)
        '${pack.id}:$key': value,
  };

  void checkOverrides(Overrides overrides, {Overrides saved = const {}}) {
    for (final id in overrides.keys.where(Pack.validId)) {
      final before = _valuesIn(saved[id]);
      final changed = _valuesIn(overrides[id])
        ..removeWhere(
          (key, value) =>
              before.containsKey(key) && jsonEquals(before[key], value),
        );
      final pack = find(id);
      for (final MapEntry(:key, :value) in changed.entries) {
        if (pack == null || !pack.acceptsValue(key, value)) {
          throw FormatException('Not a value for a variable of $id: $key');
        }
      }
    }
  }

  static Map<String, Object?> _valuesIn(Map<String, Object?>? override) =>
      const Node(id: '').overridden(override).variableValues;

  static Future<Pack> _read(
    Pack pack,
    Future<String?> Function(Pack pack, String path) textAt,
  ) async {
    final files = <String, String>{};
    for (final path in pack.files.where(Pack.reads)) {
      if (await textAt(pack, path) case final text?) files[path] = text;
    }
    try {
      return pack.read(files);
    } on FormatException catch (error) {
      return pack.failed(error.message);
    }
  }
}
