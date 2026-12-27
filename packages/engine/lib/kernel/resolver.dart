import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';
import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/sources/asked_source_id.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/kernel/sources/source_rows.dart';

final nodeDataProvider = Provider.autoDispose.family<Object?, String>((
  ref,
  id,
) {
  if (id == LauncherConfig.launcherNode) {
    return ref.watch(
      configProvider.select((config) => config.value?.launcherVariables),
    );
  }
  final node = ref.watch(
    nodesProvider.select((nodes) => nodes.value?.byId(id)),
  );
  if (node == null) return null;
  final own = switch (node.source?.at(node.id)) {
    null => null,
    final at => ref.watch(sourceValueProvider(at)).value,
  };
  return nodeDataFrom(node, own);
});

Object? nodeDataFrom(Node node, Object? own) => switch (own) {
  null => {
    'text': node.name,
    'id': node.id,
    'label': node.name,
    'category': node.category,
    ...node.data,
  },
  final Map<Object?, Object?> parts => {
    'text': node.name,
    'id': node.id,
    'label': node.name,
    'category': node.category,
    ...node.data,
    ...parts,
  },
  _ => own,
};

typedef NodeWith = ({String id, String args});

final nodeDataWithProvider = Provider.autoDispose.family<Object?, NodeWith>((
  ref,
  call,
) {
  final packs = ref.watch(packsProvider).value?.all ?? const [];
  final settings = ref.watch(packValuesProvider);
  final maker = _generatorMaking(packs, call.id);
  if (maker == null) return null;
  final (pack: owner, :generator) = maker;
  final pack = owner.id;
  final args = (jsonDecode(call.args) as Map).cast<String, Object?>();
  final plain = settings[pack] ?? const <String, Object?>{};
  final source = owner.sources[generator.from];
  final asked = source?.askedWith(args, plain);
  if (source == null || asked == null) return null;
  final rows = ref.watch(
    sourceRowsProvider((
      id: _fetchIdOf(
        pack,
        generator.from,
        asked,
        source.askedWith(const {}, plain),
      ),
      source: asked.request,
    )),
  );
  return _dataOfMadeNode(generator, rows.value, plain, asked.params, call.id);
});

({Pack pack, Generator generator})? _generatorMaking(
  List<Pack> packs,
  String id,
) {
  for (final pack in packs) {
    final generator = pack.generators.values
        .where((one) => one.makes(id))
        .firstOrNull;
    if (generator != null) return (pack: pack, generator: generator);
  }
  return null;
}

String _fetchIdOf(
  String pack,
  String source,
  AskedSource asked,
  AskedSource? byDefault,
) =>
    byDefault != null &&
        jsonEncode(byDefault.params) == jsonEncode(asked.params)
    ? '$pack:$source'
    : AskedSourceId(pack, source, asked.params).text;

Object? _dataOfMadeNode(
  Generator generator,
  List<Object?>? rows,
  Map<String, Object?> settings,
  Map<String, Object?> params,
  String id,
) {
  if (rows == null) return null;
  final made = generator.nodesFrom(rows, settings: settings, params: params);
  final node = made.where((one) => one.id == id).firstOrNull;
  return node == null ? null : nodeDataFrom(node, null);
}

typedef Watch = T Function<T>(ProviderListenable<T> provider);

final runtimeVarsProvider =
    NotifierProvider<RuntimeVars, Map<String, Map<String, Object?>>>(
      RuntimeVars.new,
    );

class RuntimeVars extends Notifier<Map<String, Map<String, Object?>>> {
  @override
  Map<String, Map<String, Object?>> build() => const {};

  void set(String component, String name, Object? value) => state = {
    ...state,
    component: {...?state[component], name: value},
  };

  void clear(String component) {
    if (state.containsKey(component)) state = {...state}..remove(component);
  }
}

const readerKey = '#node';

Object? readTemplate(Watch watch, String template, Map<String, Object?> scope) {
  final parsed = Template.parse(template);
  final reader = switch (scope[readerKey]) {
    final String id => id,
    _ => null,
  };
  final values = {
    for (final root in parsed.roots)
      root: scope.containsKey(root)
          ? scope[root]
          : watch(nodeValueProvider((root: root, reader: reader))),
  };
  return parsed.evaluate((root) => values[root]);
}

bool isShown(
  Watch watch,
  Node node,
  Map<String, Prefab> prefabs,
  Map<String, Object?> outer,
) {
  final found = resolved(node, prefabs);
  final visible = found.visibleWhen;
  if (visible == null) return true;
  final scope = scopeOf(watch, found.id, found.vars, {
    ...outer,
    if (node.isInstance) 'instance': {'id': found.id, 'name': found.name},
  });
  return isTruthy(readTemplate(watch, visible, scope.own));
}

typedef Scope = ({
  Map<String, Object?> own,

  Map<String, Object?> inner,

  Map<String, Object?> public,
});

Scope scopeOf(
  Watch watch,
  String id,
  Variables variables,
  Map<String, Object?> outer,
) {
  final runtime = watch(
    runtimeVarsProvider.select((all) => all[id] ?? const <String, Object?>{}),
  );
  final own = {...outer, readerKey: id};
  final inner = {...outer, readerKey: id};
  final public = <String, Object?>{};
  for (final MapEntry(key: name, value: variable) in variables.entries) {
    if (variable.type == VarType.nodes) continue;
    final raw = runtime.containsKey(name)
        ? runtime[name]
        : variable.result((template) => readTemplate(watch, template, own));
    final value = switch (raw) {
      final String text
          when text.isNotEmpty && variable.type == VarType.entity =>
        _nodeGiven(watch, text, variable.args, own) ??
            watch(nodeDataProvider(text)) ??
            watch(componentDataProvider(text)) ??
            (variable.args.isEmpty ? raw : null),
      _ => raw,
    };
    own[name] = value;
    if (variable.access != NodeAccess.private) inner[name] = value;
    if (variable.access == NodeAccess.public) public[name] = value;
  }
  return (own: own, inner: inner, public: public);
}

Object? _nodeGiven(
  Watch watch,
  String id,
  Map<String, Object?> args,
  Map<String, Object?> scope,
) {
  final given = <String, Object?>{
    for (final MapEntry(:key, :value) in args.entries)
      if (_given(value is String ? readTemplate(watch, value, scope) : value))
        key: value is String ? readTemplate(watch, value, scope) : value,
  };
  if (given.isEmpty) return null;
  return watch(nodeDataWithProvider((id: id, args: jsonEncode(given)))) ??
      {'id': id};
}

bool _given(Object? value) =>
    value != null &&
    !(value is String && value.trim().isEmpty) &&
    !(value is Map && value.isEmpty);

Variables variablesOf(Node item, Map<String, Prefab> prefabs) =>
    resolved(item, prefabs).vars;

const openVar = 'open';

final componentDataProvider = Provider.autoDispose.family<Object?, String>((
  ref,
  id,
) {
  final saved = ref.watch(
    configProvider.select(
      (config) => config.value?.layout.all
          .where((component) => component.id == id)
          .firstOrNull,
    ),
  );
  if (saved == null) return null;
  final prefabs = ref.watch(prefabsProvider);
  final found = overlayForm(saved, prefabs) ?? saved;
  if (!found.isContainer) {
    final variables = variablesOf(found, prefabs);
    if (!variables.values.any((v) => v.access == NodeAccess.public)) {
      return null;
    }
    return scopeOf(ref.watch, id, variables, const {}).public;
  }
  final held = saved.ownContents;
  final label = switch (found.name) {
    '' => 'Layout',
    final title => title,
  };
  return {
    'text': label,
    'id': id,
    'label': label,
    'title': found.name,
    'count': held.length,
    'bare': held.isEmpty && found.data[NodePicture.icon] == null,
    if (found.isOverlay)
      openVar:
          ref.watch(runtimeVarsProvider.select((all) => all[id]?[openVar])) ==
          true,
    ...scopeOf(ref.watch, id, found.vars, const {}).public,
  };
});

final nodeValueProvider = Provider.autoDispose
    .family<Object?, ({String root, String? reader})>((ref, ask) {
      final path = NodePath.parse(ask.root);
      if (path.isWholeId) {
        return ref.watch(nodeDataProvider(ask.root)) ??
            ref.watch(componentDataProvider(ask.root));
      }
      final layout = ref.watch(
        configProvider.select((config) => config.value?.layout),
      );
      if (layout == null) return null;
      final reading = _NodeReading(
        ref.watch,
        layout,
        ref.watch(prefabsProvider),
        ask.reader,
      );
      return reading.read(path);
    });

class _NodeReading {
  _NodeReading(this._watch, this._layout, this._prefabs, this._reader);

  final Watch _watch;
  final Layout _layout;
  final Map<String, Prefab> _prefabs;
  final String? _reader;

  Object? read(NodePath path) {
    final (start, children) = _start(path);
    if (start == null) return _nodeOrNothing(path);
    final node = _followed(start, children);
    if (node == null) return null;
    final module = path.module;
    return module == null ? _variablesOf(node) : _moduleOf(node, module);
  }

  (Node?, List<String>) _start(NodePath path) {
    final keyword = path.keyword;
    if (keyword != null) {
      final id = _keywordId(keyword);
      return (
        id == null ? null : _nodeById(id),
        path.segments.skip(1).toList(),
      );
    }
    for (var count = path.segments.length; count > 0; count--) {
      final found = _nodeById(path.idOf(count));
      if (found != null) return (found, path.segments.skip(count).toList());
    }
    return (null, const []);
  }

  Object? _nodeOrNothing(NodePath path) => path.module == null
      ? _watch(nodeDataProvider(path.idOf(path.segments.length)))
      : null;

  Node? _followed(Node start, List<String> children) {
    var node = start;
    for (final segment in children) {
      final child = _childOf(node, segment);
      if (child == null || !_mayReachChild(node, child)) return null;
      node = child;
    }
    return node;
  }

  Object? _variablesOf(Node node) {
    final scope = scopeOf(
      _watch,
      node.id,
      variablesOf(node, _prefabs),
      const {},
    );
    final shown = switch (_relation(node.id)) {
      _Relation.itself => scope.own,
      _Relation.under => scope.inner,
      _Relation.outside => scope.public,
    };
    return {...shown}..remove(readerKey);
  }

  Object? _moduleOf(Node node, String module) {
    final allowed = switch (node.accessOfModule(module)) {
      NodeAccess.private => _relation(node.id) == _Relation.itself,
      NodeAccess.protected => _relation(node.id) != _Relation.outside,
      NodeAccess.public => true,
    };
    return allowed ? resolved(node, _prefabs).values(module) : null;
  }

  bool _mayReachChild(Node parent, Node child) => switch (child.access) {
    NodeAccess.private => _reader == child.id,
    NodeAccess.protected => _relation(parent.id) != _Relation.outside,
    NodeAccess.public => true,
  };

  _Relation _relation(String id) {
    final reader = _reader;
    if (reader == null) return _Relation.outside;
    if (reader == id) return _Relation.itself;
    if (reader.startsWith('$id/')) return _Relation.under;
    final held = _nodeById(id);
    final under =
        held != null &&
        resolved(held, _prefabs).all.any((node) => node.id == reader);
    return under ? _Relation.under : _Relation.outside;
  }

  Node? _nodeById(String id) {
    final saved = _layout.find(id);
    if (saved != null) return saved;
    for (
      var at = id.lastIndexOf('/');
      at > 0;
      at = id.lastIndexOf('/', at - 1)
    ) {
      final instance = _layout.find(id.substring(0, at));
      if (instance == null || !instance.isInstance) continue;
      return resolved(
        instance,
        _prefabs,
      ).all.where((node) => node.id == id).firstOrNull;
    }
    return null;
  }

  Node? _childOf(Node node, String segment) {
    final inside = resolved(node, _prefabs);
    bool named(Node child) =>
        child.id == segment || child.id.endsWith('/$segment');
    return inside.children.where(named).firstOrNull ??
        inside.all
            .where((child) => child != inside && named(child))
            .firstOrNull;
  }

  String? _keywordId(String keyword) => switch (_reader) {
    null => null,
    final reader => switch (keyword) {
      'self' => reader,
      'parent' => _parentOf(reader),
      _ => _rootOf(reader),
    },
  };

  String? _parentOf(String id) {
    final saved = _layout.all
        .where((node) => node.children.any((child) => child.id == id))
        .firstOrNull;
    if (saved != null) return saved.id;
    final instance = _instanceHolding(id);
    return instance == null
        ? null
        : resolved(instance, _prefabs).all
              .where((node) => node.children.any((child) => child.id == id))
              .firstOrNull
              ?.id;
  }

  String? _rootOf(String id) {
    if (_layout.find(id) == null) return _instanceHolding(id)?.id;
    return _layout.screens
        .where((screen) => screen.root.all.any((node) => node.id == id))
        .firstOrNull
        ?.root
        .id;
  }

  Node? _instanceHolding(String id) {
    for (
      var at = id.lastIndexOf('/');
      at > 0;
      at = id.lastIndexOf('/', at - 1)
    ) {
      final instance = _layout.find(id.substring(0, at));
      if (instance != null && instance.isInstance) return instance;
    }
    return null;
  }
}

enum _Relation { itself, under, outside }

final valueProvider = Provider.autoDispose.family<Object?, String>(
  (ref, root) =>
      ref.watch(nodeDataProvider(root)) ??
      ref.watch(componentDataProvider(root)),
);

final templateProvider = Provider.autoDispose.family<String, String>(
  (ref, source) => valueText(readTemplate(ref.watch, source, const {})),
);
