import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/packs/icon_sets.dart';
import 'package:openlauncher/core/packs/pack.dart';
import 'package:openlauncher/core/packs/pack_layout.dart';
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
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/tree/screen.dart';
import 'package:openlauncher_domain/tree/tree_repair.dart';
import 'package:openlauncher_domain/variables/variable.dart';

/// A pack's nodes, sources, generators, prefabs and screens. A pack writes
/// short names; each is its own unless it says another pack's, `other:name`,
/// and is read as `<pack>:<name>`.
@immutable
class PackContents {
  PackContents(
    this.pack, {
    List<Node> nodes = const [],
    this.sources = const {},
    this.generators = const {},
    this.prefabs = const [],
    this.screens = const {},
    this.start,
    this.inbox,
  }) : node = pack.nodeHolding(nodes);

  final Pack pack;

  /// The node the pack is; the nodes it defines are its children.
  final Node node;

  List<Node> get nodes => node.children;

  /// By file name.
  final Map<String, Source> sources;
  final Map<String, Generator> generators;

  final List<Prefab> prefabs;

  /// Screens to start from, by id, in file order.
  final Map<String, Screen> screens;

  /// The screen marked `"start": true`, if any: what the launcher opens on
  /// when this pack's screens are the layout.
  final String? start;

  /// The container named by the [start] screen's `"inbox"`: where new apps
  /// go.
  final String? inbox;

  /// Its screens as a layout opening on [start]; null without one.
  Layout? get starting => switch (start) {
    final start? => Layout(
      screens: [...screens.values],
      inbox: inbox ?? Screen.rootId(start),
      startup: Startup(start),
    ).normalised(),
    null => null,
  };

  /// Whether [path] is one of the files read here. Files of the old layout
  /// and entity files are, so that [parse] can say so.
  static bool reads(String path) =>
      PackFile.isPackDefs(path) ||
      PackFile.defsFeatureOf(path) != null ||
      PackFile.of(path) != null ||
      PackFile.isOld(path) ||
      PackFile.isEntity(path);

  /// Reads [files], JSON text by path, giving the names in them their full
  /// ids. Throws a [FormatException] saying what is wrong.
  static PackContents parse(Pack pack, Map<String, String> files) {
    if (pack.outdated case final outdated?) throw FormatException(outdated);
    final old = files.keys.where(PackFile.isOld).firstOrNull;
    if (old != null) {
      throw FormatException(
        '$old is in the old pack layout: a pack has a folder for each '
        'feature, holding files like source.jsonc or prefab.jsonc',
      );
    }
    if (files.keys.where(PackFile.isEntity).firstOrNull case final entity?) {
      throw FormatException('$entity is a node now: name it node.json');
    }
    return _Reading(pack, _decoded(files)).contents();
  }

  static Map<String, Object?> _decoded(Map<String, String> files) {
    final pack = <DefsLevel>[];
    final features = <String, DefsLevel>{};
    for (final MapEntry(key: path, value: text) in files.entries) {
      if (PackFile.isPackDefs(path)) {
        pack.add(defsLevelOf(decodeJson(text, source: path), path));
      } else if (PackFile.defsFeatureOf(path) case final feature?) {
        features[feature] = defsLevelOf(decodeJson(text, source: path), path);
      }
    }
    final decoded = <String, Object?>{};
    for (final MapEntry(key: path, value: text) in files.entries) {
      final file = PackFile.of(path);
      if (file == null) continue;
      final json = decodeJson(text, source: path);
      decoded[path] = file.type == PackType.field
          ? json
          : expandJson(
              json,
              levels: [?features[file.feature], ...pack],
              source: path,
            );
    }
    return decoded;
  }
}

/// A pack's files being read into its [PackContents].
class _Reading {
  _Reading(this.pack, Map<String, Object?> decoded)
    : items = [
        for (final MapEntry(key: path, value: json) in decoded.entries)
          for (final item in PackFile.of(path)!.items(path, json))
            (PackFile.of(path)!.type, item),
      ] {
    glue = _Glue(
      pack,
      {
        for (final (type, item) in items)
          if (type == PackType.node)
            if (item.json['id'] case final String id) id,
      },
      {
        for (final (type, item) in items)
          if (type == PackType.field) item.name,
      },
    );
  }

  final Pack pack;
  final List<(PackType, PackItem)> items;
  late final _Glue glue;

  final nodes = <Node>[];
  final sources = <String, Source>{};
  final generators = <String, Generator>{};
  final prefabs = <Prefab>[];
  final screens = <String, Screen>{};
  String? start, inbox;

  PackContents contents() {
    for (final (type, item) in items) {
      _read(type, item);
    }
    glue.nameFieldPacks(pack.variables);
    _requireNamedPacksListed();
    _requireNamedSources();
    _requireSourcesOfGenerators();
    return PackContents(
      pack,
      nodes: nodes,
      sources: sources,
      generators: generators,
      prefabs: prefabs,
      screens: screens,
      start: start,
      inbox: inbox,
    );
  }

  Source _readSource(PackItem item) {
    final source =
        Source.fromJson(glue.source(item.json)) ??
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

  void _read(PackType type, PackItem item) {
    switch (type) {
      case PackType.node:
        _readNode(item);
      case PackType.source:
        _named(sources, item, _readSource(item));
      case PackType.generator:
        _named(generators, item, _readGenerator(item));
      case PackType.prefab:
        _readPrefab(item);
      case PackType.screen:
        _readScreen(item);
      // Premade fields are read with pack.json, not here.
      case PackType.field:
        break;
    }
  }

  void _named<T>(Map<String, T> into, PackItem item, T made) {
    if (into.containsKey(item.name)) {
      throw FormatException('${item.where} is a second "${item.name}"');
    }
    into[item.name] = made;
  }

  void _readNode(PackItem item) {
    if (glue.defined(item.where, item.json)
        case {'id': final String _} && final Map<Object?, Object?> json) {
      nodes.add(Node.fromJson(json).withDeviceName());
    } else {
      throw FormatException('${item.where} needs an "id"');
    }
  }

  Generator _readGenerator(PackItem item) =>
      Generator.fromJson(
        glue.generator(
          item.where,
          item.json,
          variables: _variablesOfSource(item.json['from']),
        ),
      ) ??
      (throw FormatException('${item.where} needs "from" and "node"'));

  /// The names the source called [name] takes, which its generator reads.
  Set<String> _variablesOfSource(Object? name) => {
    for (final (type, item) in items)
      if (type == PackType.source && item.name == name)
        if (item.json['variables'] case final Map<Object?, Object?> variables)
          for (final key in variables.keys) '$key',
  };

  void _readPrefab(PackItem item) {
    final prefab = Prefab.fromJson(glue.defined(item.where, item.json));
    if (prefab == null) {
      throw FormatException('${item.where} needs an "id" and a "root"');
    }
    prefabs.add(prefab);
  }

  void _readScreen(PackItem item) {
    if (glue.defined(item.where, item.json)
        case {'id': final String id} && final Map<Object?, Object?> json) {
      screens[id] = Screen.fromJson(json);
      if (json['start'] == true && start == null) {
        start = id;
        inbox = jsonOptional<String>(json, 'inbox');
      }
    } else {
      throw FormatException('${item.where} needs an "id"');
    }
  }

  void _requireNamedPacksListed() {
    for (final other in glue.named) {
      if (other != pack.id && !pack.requires.contains(other)) {
        throw FormatException(
          'It names the pack "$other", which pack.json does not require',
        );
      }
    }
  }

  void _requireNamedSources() {
    final generated = [
      for (final generator in generators.values)
        if (generator.node['id'] is String) Node.fromJson(generator.node),
    ];
    for (final node in [...nodes, ...generated]) {
      if (node.source case final named?
          when !named.isAddress && named.name != null) {
        if (!sources.containsKey(named.name)) {
          throw FormatException(
            '"${node.id}" reads "${named.name}", which is not a source of '
            'this pack',
          );
        }
      }
    }
  }

  void _requireSourcesOfGenerators() {
    for (final MapEntry(key: name, value: generator) in generators.entries) {
      if (!sources.containsKey(generator.from)) {
        throw FormatException(
          'The generator "$name" reads "${generator.from}", which is not a '
          'source of this pack',
        );
      }
    }
  }
}

/// What the installed packs call node categories, in their order.
final categoriesProvider = Provider<Map<String, String>>(
  (ref) => Pack.categoriesOf(ref.watch(packsProvider).value ?? const []),
);

/// What each installed pack holds, or why it cannot be read, by pack id.
final packReadingsProvider = FutureProvider<Map<String, PackReading>>((
  ref,
) async {
  final packs = await ref.watch(packsProvider.future);
  final read = ref.watch(packReaderProvider);
  return {for (final pack in packs) pack.id: await _readingOf(pack, read)};
});

/// What every installed pack holds; packs that cannot be read are left out.
final packContentsProvider = FutureProvider<List<PackContents>>((ref) async {
  final readings = await ref.watch(packReadingsProvider.future);
  return [for (final reading in readings.values) ?reading.contents];
});

/// Why each pack that cannot be read cannot, by pack id.
final packLoadErrorsProvider = FutureProvider<Map<String, String>>((ref) async {
  final readings = await ref.watch(packReadingsProvider.future);
  return {
    for (final MapEntry(:key, :value) in readings.entries) key: ?value.error,
  };
});

/// A pack's contents, or the reason they could not be read.
typedef PackReading = ({PackContents? contents, String? error});

Future<PackReading> _readingOf(Pack pack, PackReader read) async {
  final files = <String, String>{};
  for (final path in pack.files.where(PackContents.reads)) {
    final bytes = await read(pack, path);
    if (bytes != null) files[path] = utf8.decode(bytes, allowMalformed: true);
  }
  try {
    return (contents: PackContents.parse(pack, files), error: null);
  } on FormatException catch (error) {
    return (contents: null, error: error.message);
  }
}

/// Gives the names a pack writes their full ids. The ids it defines are its
/// own; a name it refers to is its own too unless it says another pack's.
/// Template roots are its own only where they name one of its nodes.
class _Glue {
  _Glue(this.pack, this.nodes, this.fields);

  final Pack pack;

  /// Names of the premade fields it defines in `fields/`.
  final Set<String> fields;

  /// Short ids of the nodes it defines in `node.json` files.
  final Set<String> nodes;

  /// The other packs it names.
  final named = <String>{};

  static final _slot = RegExp(r'\{\{(.*?)\}\}');

  String _id(String path, Object? short) => switch (short) {
    final String short when isNodeId(short) => '${pack.id}:$short',
    _ => throw FormatException(
      '$path: "$short" must be letters, digits, "_" and "-"',
    ),
  };

  String _ref(String name) {
    if (name.contains('://') || name.contains('{{')) return name;
    final at = name.indexOf(':');
    if (at < 0) return '${pack.id}:$name';
    named.add(name.substring(0, at));
    return name;
  }

  /// [text] with the template roots that name its nodes given in full.
  /// Quoted text is left as it is.
  String _text(String text) => !isTemplate(text)
      ? text
      : text.replaceAllMapped(
          _slot,
          (slot) => '{{${_withUnquotedRootsInFull(slot[1]!)}}}',
        );

  String _withUnquotedRootsInFull(String path) => path.replaceAllMapped(
    _unquoted,
    (part) => part[1] != null ? part[0]! : _withRootsInFull(part[0]!),
  );

  String _withRootsInFull(String text) => text.replaceAllMapped(_root, (root) {
    final name = root[2]!;
    return nodes.contains(name) &&
            !_readByGenerators.contains(name) &&
            !_local.contains(name)
        ? '${root[1]}${pack.id}:$name'
        : root[0]!;
  });

  /// What a generator's slots read besides nodes: a node of the same name is
  /// still reached as `pack:name`.
  static const _readByGenerators = {'row', 'settings', 'tables'};

  /// Names that are not nodes in what is being read: the variables a tree
  /// declares, or those of the source a generator reads.
  Set<String> _local = const {};

  static final _unquoted = RegExp('(\'[^\']*\'|"[^"]*")|[^\'"]+');

  /// A name where a value's path starts: at the start, or after a space,
  /// bracket or comparison, and before a step, space, pipe or the end.
  static final _root = RegExp(
    r'(^|[\s(!=<>?:])([A-Za-z][\w-]*)(?=[.\s|\[/#]|$)',
  );

  /// [json] with its prefabs (named as instances, cards, templates or in
  /// rules), node variables, step nodes and template roots in full.
  Object? _tree(Object? json) => walkJson(
    json,
    onText: _text,
    onEntry: (key, value, walk) => switch ((key, value)) {
      ('prefab' || 'card' || 'template', final String prefab) => _ref(prefab),
      ('variables', final Map<Object?, Object?> vars) => _variablesInFull(vars),
      ('node', final String node) => _ref(node),
      ('prefabRules', final Map<Object?, Object?> rules) => _rulesInFull(rules),
      _ => walk(value),
    },
  );

  Map<String, Object?> _rulesInFull(Map<Object?, Object?> rules) => {
    for (final MapEntry(:key, :value) in rules.entries)
      if (key is String) _ref(key): _tree(value),
  };

  Map<String, Object?> _variablesInFull(Map<Object?, Object?> variables) => {
    for (final MapEntry(key: name, value: variable) in variables.entries)
      _freeName('$name'): switch (variable) {
        {'type': 'entity', 'value': final String id} => {
          ..._tree(variable) as Map<String, Object?>,
          'value': _ref(id),
        },
        {'type': final String type} when _isPremadeField(type) => {
          ..._tree(variable) as Map<String, Object?>,
          'type': _ref(type),
        },
        _ => _tree(variable),
      },
  };

  String _freeName(String name) => isFreeName(name)
      ? name
      : throw FormatException('"$name" is a word that starts an address');

  /// Notes the packs whose premade fields [variables] are typed as.
  void nameFieldPacks(Variables variables) {
    for (final variable in variables.values) {
      if (variable.field case final field?) _ref(field);
    }
  }

  /// Whether a variable's `type` names a premade field and not a plain type.
  bool _isPremadeField(String type) {
    if (fields.contains(type) && Variable.typeOf(type).$1 != VarType.field) {
      throw FormatException(
        '"$type" is a reserved name: write "${pack.id}:$type" '
        'for the field of that name',
      );
    }
    return Variable.typeOf(type).$1 == VarType.field;
  }

  /// A source: [json] with the premade fields its variables are given in
  /// full.
  Object? source(Object? json) => switch (json) {
    {'variables': final Map<Object?, Object?> variables} &&
        final Map<Object?, Object?> json =>
      {...json, 'variables': _variablesInFull(variables)},
    _ => json,
  };

  /// A generator's node id is a template: its own text has no ":". Its
  /// source's [variables] are read as they are.
  Object? generator(
    String path,
    Object? json, {
    Set<String> variables = const {},
  }) => _withLocal(variables, () => _generator(path, json));

  Object? _generator(String path, Object? json) => switch (json) {
    {'node': {'id': final String id} && final Map<Object?, Object?> node} &&
        final Map<Object?, Object?> json =>
      {
        ...json,
        'node': {
          ..._tree({...node}..remove('id')) as Map<String, Object?>,
          'id': switch (id.replaceAll(_slot, '')) {
            final literal when literal.contains(':') => throw FormatException(
              '$path: "$id" must be a name without ":"',
            ),
            _ => '${pack.id}:$id',
          },
        },
      },
    _ => json,
  };

  /// A node, prefab or screen: [json] with its own id given in full. The
  /// variables it declares are read as they are.
  Object? defined(String path, Object? json) => switch (json) {
    {'id': final Object? id} && final Map<Object?, Object?> json => {
      ...?_withLocal(_declaredIn(json), () => _tree({...json}..remove('id')))
          as Map<String, Object?>?,
      'id': _id(path, id),
    },
    _ => json,
  };

  T _withLocal<T>(Set<String> names, T Function() read) {
    _local = names;
    try {
      return read();
    } finally {
      _local = const {};
    }
  }

  /// The names declared under `variables` anywhere in [json].
  static Set<String> _declaredIn(Object? json, [Set<String>? into]) {
    final names = into ?? <String>{};
    switch (json) {
      case final Map<Object?, Object?> map:
        if (map['variables'] case final Map<Object?, Object?> variables) {
          names.addAll(variables.keys.map((name) => '$name'));
        }
        for (final value in map.values) {
          _declaredIn(value, names);
        }
      case final List<Object?> list:
        for (final item in list) {
          _declaredIn(item, names);
        }
    }
    return names;
  }
}
