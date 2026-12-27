import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:openlauncher_domain/json/json_expand.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/json/json_walk.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/address.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_domain/packs/generator.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/pack_file.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/tree/screen.dart';
import 'package:openlauncher_domain/variables/variable.dart';

class PackLoader {
  PackLoader(this.pack, Map<String, String> files) : _files = files;

  static bool reads(String path) =>
      PackFile.isPackDefs(path) ||
      PackFile.defsFeatureOf(path) != null ||
      PackFile.of(path) != null ||
      PackFile.isOld(path) ||
      PackFile.isEntity(path);

  static const _neverNodes = {'row', 'settings', 'tables'};

  final Pack pack;
  final Map<String, String> _files;

  late final List<(PackType, PackItem)> _items = _readItems();
  late final Set<String> _nodeNames = {
    for (final item in _of(PackType.node)) '${item.json['id']}',
  };
  late final Set<String> _fieldNames = {
    for (final item in _of(PackType.field)) item.name,
  };

  Pack load() {
    if (pack.outdated case final outdated?) throw FormatException(outdated);
    _refuseOldLayouts();
    for (final variable in pack.variables.values) {
      if (variable.field case final field?) _named(field);
    }
    final sources = _byName(PackType.source, _source);
    final generators = _byName(PackType.generator, _generator);
    final nodes = _of(PackType.node).map(_node).toList();
    _requireSources(sources, generators, nodes);
    final screens = [
      for (final item in _of(PackType.screen)) (item, _screen(item)),
    ];
    final start = screens
        .where((screen) => screen.$1.json['start'] == true)
        .firstOrNull;
    return pack.copyWith(
      nodes: [...pack.nodes, ...nodes],
      sources: {...pack.sources, ...sources},
      generators: {...pack.generators, ...generators},
      prefabs: [...pack.prefabs, ..._of(PackType.prefab).map(_prefab)],
      screens: {for (final (_, screen) in screens) screen.id: screen},
      start: start?.$2.id,
      inbox: start == null
          ? null
          : jsonOptional<String>(start.$1.json, 'inbox'),
    );
  }

  void _refuseOldLayouts() {
    if (_files.keys.where(PackFile.isOld).firstOrNull case final old?) {
      throw FormatException(
        '$old is in the old pack layout: a pack has a folder for each '
        'feature, holding files like source.jsonc or prefab.jsonc',
      );
    }
    if (_files.keys.where(PackFile.isEntity).firstOrNull case final entity?) {
      throw FormatException('$entity is a node now: name it node.json');
    }
  }

  List<(PackType, PackItem)> _readItems() {
    final packDefs = <DefsLevel>[];
    final featureDefs = <String, DefsLevel>{};
    for (final MapEntry(key: path, value: text) in _files.entries) {
      if (PackFile.isPackDefs(path)) {
        packDefs.add(defsLevelOf(decodeJson(text, source: path), path));
      } else if (PackFile.defsFeatureOf(path) case final feature?) {
        featureDefs[feature] = defsLevelOf(
          decodeJson(text, source: path),
          path,
        );
      }
    }
    final items = <(PackType, PackItem)>[];
    for (final MapEntry(key: path, value: text) in _files.entries) {
      final file = PackFile.of(path);
      if (file == null) continue;
      final json = decodeJson(text, source: path);
      final expanded = file.type == PackType.field
          ? json
          : expandJson(
              json,
              levels: [?featureDefs[file.feature], ...packDefs],
              source: path,
            );
      items.addAll(file.items(path, expanded).map((item) => (file.type, item)));
    }
    return items;
  }

  Iterable<PackItem> _of(PackType type) =>
      _items.where((typed) => typed.$1 == type).map((typed) => typed.$2);

  Map<String, T> _byName<T>(PackType type, T Function(PackItem item) read) {
    final made = <String, T>{};
    for (final item in _of(type)) {
      if (made.containsKey(item.name)) {
        throw FormatException('${item.where} is a second "${item.name}"');
      }
      made[item.name] = read(item);
    }
    return made;
  }

  Source _source(PackItem item) {
    final source =
        Source.fromJson({
          ...item.json,
          if (item.json['variables'] case final Map<Object?, Object?> variables)
            'variables': _variables(variables, const {}),
        }) ??
        (throw FormatException(
          '${item.where} needs a "url" starting http://, https://, os:// or '
          'launcher://, and a method of GET or POST',
        ));
    final reserved = source.variables.keys.where(
      Source.reservedVariables.contains,
    );
    if (reserved.isNotEmpty) {
      throw FormatException(
        '${item.where} has a variable "${reserved.first}", a name the '
        'launcher reads itself',
      );
    }
    if (source.auth case final profile? when !pack.auth.containsKey(profile)) {
      throw FormatException(
        '${item.where} names auth "$profile", not in pack.json',
      );
    }
    return source.inPack(pack.id);
  }

  Generator _generator(PackItem item) {
    final node = item.json['node'];
    if (node is! Map || node['id'] is! String) {
      return Generator.fromJson(item.json) ??
          (throw FormatException('${item.where} needs "from" and "node"'));
    }
    final id = node['id'] as String;
    if (Template.withoutSlots(id).contains(':')) {
      throw FormatException('${item.where}: "$id" must be a name without ":"');
    }
    final from = _of(PackType.source)
        .where((source) => source.name == item.json['from'])
        .firstOrNull;
    final local = {...jsonObject(from?.json['variables']).keys};
    return Generator.fromJson({
          ...item.json,
          'node': {
            ...jsonObject(_tree({...node}..remove('id'), local)),
            'id': '${pack.id}:$id',
          },
        }) ??
        (throw FormatException('${item.where} needs "from" and "node"'));
  }

  Node _node(PackItem item) =>
      Node.fromJson(_defined(item, 'needs an "id"')).withDeviceName();

  Screen _screen(PackItem item) =>
      Screen.fromJson(_defined(item, 'needs an "id"'));

  Prefab _prefab(PackItem item) =>
      Prefab.fromJson(_defined(item, 'needs an "id" and a "root"')) ??
      (throw FormatException('${item.where} needs an "id" and a "root"'));

  void _requireSources(
    Map<String, Source> sources,
    Map<String, Generator> generators,
    List<Node> nodes,
  ) {
    final generated = [
      for (final generator in generators.values)
        if (generator.node['id'] is String) Node.fromJson(generator.node),
    ];
    for (final node in [...nodes, ...generated]) {
      final named = node.source;
      if (named == null || named.isAddress || named.name == null) continue;
      if (!sources.containsKey(named.name)) {
        throw FormatException(
          '"${node.id}" reads "${named.name}", which is not a source of '
          'this pack',
        );
      }
    }
    for (final MapEntry(key: name, value: generator) in generators.entries) {
      if (!sources.containsKey(generator.from)) {
        throw FormatException(
          'The generator "$name" reads "${generator.from}", which is not a '
          'source of this pack',
        );
      }
    }
  }

  Json _defined(PackItem item, String whatItNeeds) {
    final id = item.json['id'];
    if (id == null) throw FormatException('${item.where} $whatItNeeds');
    if (id is! String || !isNodeId(id)) {
      throw FormatException(
        '${item.where}: "$id" must be letters, digits, "_" and "-"',
      );
    }
    final local = _declaredIn(item.json);
    return {
      ...jsonObject(_tree({...item.json}..remove('id'), local)),
      'id': '${pack.id}:$id',
    };
  }

  static Set<String> _declaredIn(Object? json) => switch (json) {
    final Map<Object?, Object?> map => {
      ...jsonObject(map['variables']).keys,
      ...map.values.expand(_declaredIn),
    },
    final List<Object?> list => {...list.expand(_declaredIn)},
    _ => const {},
  };

  String _named(String name) {
    if (name.contains('://') || isTemplate(name)) return name;
    if (!name.contains(':')) return '${pack.id}:$name';
    final other = name.split(':').first;
    if (other != pack.id && !pack.requires.contains(other)) {
      throw FormatException(
        'It names the pack "$other", which pack.json does not require',
      );
    }
    return name;
  }

  Object? _tree(Object? json, Set<String> local) => walkJson(
    json,
    onText: (text) => Template.renameRoots(
      text,
      (root) =>
          _nodeNames.contains(root) &&
              !local.contains(root) &&
              !_neverNodes.contains(root)
          ? '${pack.id}:$root'
          : root,
    ),
    onEntry: (key, value, walk) => switch ((key, value)) {
      ('prefab' || 'card' || 'template' || 'node', final String name) => _named(
        name,
      ),
      ('variables', final Map<Object?, Object?> variables) => _variables(
        variables,
        local,
      ),
      ('prefabRules', final Map<Object?, Object?> rules) => {
        for (final MapEntry(key: prefab, value: rule) in rules.entries)
          if (prefab is String) _named(prefab): walk(rule),
      },
      _ => walk(value),
    },
  );

  Json _variables(Map<Object?, Object?> variables, Set<String> local) => {
    for (final MapEntry(key: name, value: variable) in variables.entries)
      _checkedName('$name', variable): switch (_tree(variable, local)) {
        {'type': 'node', 'value': final String id} && final Json full => {
          ...full,
          'value': _named(id),
        },
        {'type': final String type} && final Json full
            when _isPremadeField(type) =>
          {...full, 'type': _named(type)},
        final full => full,
      },
  };

  static String _checkedName(String name, Object? variable) {
    if (!isFreeName(name)) {
      throw FormatException('"$name" is a word that starts an address');
    }
    if (variable case {'type': 'entity'}) {
      throw FormatException('"$name" has the type "entity", now "node"');
    }
    return name;
  }

  bool _isPremadeField(String type) {
    final isField = Variable.typeOf(type).$1 == VarType.field;
    if (_fieldNames.contains(type) && !isField) {
      throw FormatException(
        '"$type" is a reserved name: write "${pack.id}:$type" '
        'for the field of that name',
      );
    }
    return isField;
  }
}
