import 'package:meta/meta.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node_access.dart';
import 'package:openlauncher_domain/nodes/transform.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_domain/tree/tree_ids.dart';
import 'package:openlauncher_domain/variables/variable.dart';

export 'package:openlauncher_domain/nodes/transform.dart';

typedef Overrides = Map<String, Map<String, Object?>>;

Overrides overridesFromJson(Object? json) => {
  if (json case final Map<Object?, Object?> all)
    for (final MapEntry(:key, :value) in all.entries)
      if (key is String && value is Map<Object?, Object?>) key: value.cast(),
};

Overrides withOverride(
  Overrides overrides,
  String id,
  Map<String, Object?> values, [
  String? module,
]) {
  final was = overrides[id] ?? const <String, Object?>{};
  final Map<String, Object?> next;
  if (module == null) {
    next = {...was, ...values}..removeWhere((_, value) => value == null);
  } else {
    final modules = jsonObject(was['modules']);
    final set = {...jsonObject(modules[module]), ...values}
      ..removeWhere((_, value) => value == null);
    next = {
      ...was,
      'modules': {
        for (final MapEntry(:key, :value) in modules.entries)
          if (key != module) key: value,
        if (set.isNotEmpty) module: set,
      },
    };
  }
  next.removeWhere((_, value) => value is Map && value.isEmpty);
  return {
    for (final MapEntry(:key, :value) in overrides.entries)
      if (key != id) key: value,
    if (next.isNotEmpty) id: next,
  };
}

Overrides overridesOver(Overrides under, Overrides over) {
  var result = under;
  for (final MapEntry(key: id, value: set) in over.entries) {
    result = _withSetOver(result, id, set);
  }
  return result;
}

Overrides _withSetOver(
  Overrides overrides,
  String id,
  Map<String, Object?> set,
) {
  var result = overrides;
  for (final MapEntry(:key, :value) in set.entries) {
    result = key == 'modules'
        ? _withModulesOver(result, id, jsonObject(value))
        : withOverride(result, id, {key: value});
  }
  return result;
}

Overrides _withModulesOver(
  Overrides overrides,
  String id,
  Map<String, Object?> modules,
) {
  var result = overrides;
  for (final MapEntry(key: module, :value) in modules.entries) {
    result = withOverride(result, id, jsonObject(value), module);
  }
  return result;
}

final _bare = Expando<ModuleValues>();

typedef Modules = Map<String, ModuleValues>;

Modules modulesFromJson(Object? json) => {
  if (json case final Map<Object?, Object?> all)
    for (final MapEntry(:key, :value) in all.entries)
      if (key is String && value is Map<Object?, Object?>) key: value.cast(),
};

@immutable
class Node {
  const Node({
    required this.id,
    this.name = '',
    this.prefab,
    this.variant,
    this.transform = NodeTransform.fill,
    this.modules = const {},
    this.children = const [],
    this.overrides = const {},
    this.access = NodeAccess.protected,
    this.moduleAccess = const {},
    this.category = '',
    this.inbox = false,
  });

  factory Node.layout({
    required String id,
    String name = '',
    LayoutMode mode = LayoutMode.flow,
    int columns = LayoutModule.defaultColumns,
    List<Node> children = const [],
    Style style = const {},
    ModuleValues layout = const {},
    ModuleValues? scroll,
    ModuleValues? overlay,
    Map<String, Map<String, Object?>> prefabRules = const {},
    Variables vars = const {},
    Triggers on = const {},
    double w = 1,
    double h = 1,
    double? x,
    double? y,
    double? flex,
    double? aspect,
  }) {
    final cells = mode == LayoutMode.flow || mode == LayoutMode.grid;
    return Node(
      id: id,
      name: name,
      children: children,
      modules: {
        if (mode != LayoutMode.free)
          layoutModule.name: {'mode': mode.name, 'columns': columns, ...layout},
        scrollModule.name: ?scroll ?? (cells ? const {'down': true} : null),
        overlayModule.name: ?overlay,
        if (style.isNotEmpty) styleModule.name: style,
        if (prefabRules.isNotEmpty) prefabRulesModule.name: prefabRules,
        if (vars.isNotEmpty) variablesModule.name: variablesToJson(vars),
        if (on.isNotEmpty) triggersModule.name: triggersToJson(on),
        sizingModule.name: ?_sizing(w, h, x, y, flex, aspect),
      },
    );
  }

  factory Node.of(
    String nodeId, {
    required String id,
    required String prefab,
    required String variable,
    double w = 1,
    double h = 1,
    double? x,
    double? y,
    String? variant,
    Overrides overrides = const {},
    Style style = const {},
    Triggers on = const {},
  }) => Node(
    id: id,
    prefab: prefab,
    variant: variant,
    overrides: overrides,
    modules: {
      variablesModule.name: variablesToJson({
        variable: Variable(nodeId, type: VarType.entity),
      }),
      if (style.isNotEmpty) styleModule.name: style,
      if (on.isNotEmpty) triggersModule.name: triggersToJson(on),
      sizingModule.name: ?_sizing(w, h, x, y, null, null),
    },
  );

  static ModuleValues? _sizing(
    double w,
    double h,
    double? x,
    double? y,
    double? flex,
    double? aspect,
  ) {
    final sizing = {
      if (w != 1) 'w': tidy(w),
      if (h != 1) 'h': tidy(h),
      if (x != null) 'x': tidy(x),
      if (y != null) 'y': tidy(y),
      if (flex != null) 'flex': tidy(flex),
      'aspect': ?aspect,
    };
    return sizing.isEmpty ? null : sizing;
  }

  static const maxDepth = 4;

  final String id;

  final String name;

  final String? prefab;

  final String? variant;

  final NodeTransform transform;

  final Modules modules;

  final List<Node> children;

  final Overrides overrides;

  final NodeAccess access;

  final Map<String, NodeAccess> moduleAccess;

  final String category;

  final bool inbox;

  NodeAccess accessOfModule(String module) =>
      moduleAccess[module] ?? NodeAccess.private;

  bool get isInstance => prefab != null;

  ModuleValues? values(String module) => switch (modules[module]) {
    final values? when switchedOff(values) => null,
    final values? when values.containsKey(enabledKey) => _bare[values] ??= {
      ...values,
    }..remove(enabledKey),
    final values => values,
  };

  bool has(String module) => values(module) != null;

  bool added(String module) => modules.containsKey(module);

  bool isOff(String module) => switchedOff(modules[module]);

  Node withModule(String module, ModuleValues? values) => _put(
    module,
    values == null
        ? null
        : ({enabledKey: modules[module]?[enabledKey], ...values}
            ..removeWhere((key, value) => key == enabledKey && value == null)),
  );

  Node withValue(String module, String key, Object? value) => _put(
    module,
    {...?modules[module], key: value}..removeWhere((_, value) => value == null),
  );

  Node _put(String module, ModuleValues? values) => copyWith(
    modules: {
      for (final MapEntry(:key, :value) in modules.entries)
        if (key != module) key: value,
      module: ?values,
    },
  );

  Node overridden(Map<String, Object?>? set) {
    if (set == null || set.isEmpty) return this;
    final over = modulesFromJson(set['modules']);
    return Node(
      id: id,
      name: switch (set['name']) {
        final String name => name,
        _ => name,
      },
      prefab: prefab,
      variant: variant,
      transform: set.containsKey('transform')
          ? NodeTransform.fromJson(set['transform'])
          : transform,
      modules: _kept({
        ...modules,
        for (final MapEntry(key: module, :value) in over.entries)
          module: (moduleNamed(module)?.merge ?? mergeValues)(
            modules[module] ?? const {},
            value,
          ),
      }),
      children: children,
      overrides: overrides,
      access: access,
      moduleAccess: moduleAccess,
      category: category,
      inbox: inbox,
    );
  }

  Iterable<Node> get all sync* {
    yield this;
    for (final child in children) {
      yield* child.all;
    }
  }

  static String autoId(String nodeId, [String? name]) {
    final tail = nodeId.split(RegExp('[:/]')).last;
    return tail.contains('.')
        ? packageSlug(tail)
        : slugOf(name ?? '', slugOf(tail));
  }

  Node copyWith({
    String? id,
    String? name,
    String? prefab,
    String? variant,
    NodeTransform? transform,
    Modules? modules,
    List<Node>? children,
    Overrides? overrides,
    NodeAccess? access,
    Map<String, NodeAccess>? moduleAccess,
    String? category,
    bool? inbox,
  }) => Node(
    id: id ?? this.id,
    name: name ?? this.name,
    prefab: prefab ?? this.prefab,
    variant: variant ?? this.variant,
    transform: transform ?? this.transform,
    modules: modules ?? this.modules,
    children: children ?? this.children,
    overrides: overrides ?? this.overrides,
    access: access ?? this.access,
    moduleAccess: moduleAccess ?? this.moduleAccess,
    category: category ?? this.category,
    inbox: inbox ?? this.inbox,
  );

  Node withVariant(String? variant) => Node(
    id: id,
    name: name,
    prefab: prefab,
    variant: variant,
    transform: transform,
    modules: modules,
    children: children,
    overrides: overrides,
    access: access,
    moduleAccess: moduleAccess,
    category: category,
    inbox: inbox,
  );

  factory Node.fromJson(Map<Object?, Object?> json) {
    final id = jsonRequired<String>(json, 'id');
    final prefab = jsonOptional<String>(json, 'prefab');
    final modules = modulesFromJson(json['modules']);
    final holders = prefab == null
        ? const <Node>[]
        : _slotHolders(id, modules[variablesModule.name] ?? const {});
    return Node(
      id: id,
      name: jsonOptional<String>(json, 'name') ?? '',
      prefab: prefab,
      variant: jsonOptional<String>(json, 'variant'),
      transform: NodeTransform.fromJson(json['transform']),
      modules: _withoutHeldVariables(modules, holders),
      children: [...jsonList(json, 'children', Node.fromJson), ...holders],
      overrides: overridesFromJson(json['overrides']),
      access: NodeAccess.named(json['access'], NodeAccess.protected),
      moduleAccess: _moduleAccessFromJson(json['moduleAccess']),
      category: jsonOptional<String>(json, 'category') ?? '',
      inbox: json['inbox'] == true,
    );
  }

  static Map<String, NodeAccess> _moduleAccessFromJson(Object? json) {
    final levels = <String, NodeAccess>{};
    if (json is Map<Object?, Object?>) {
      for (final MapEntry(:key, :value) in json.entries) {
        final level = NodeAccess.named(value, NodeAccess.private);
        if (key is String && level != NodeAccess.private) levels[key] = level;
      }
    }
    return levels;
  }

  static List<Node> _slotHolders(String id, ModuleValues variables) => [
    for (final MapEntry(key: name, :value) in variables.entries)
      if (_heldNodes(value) case final nodes?) _slotHolder(id, name, nodes),
  ];

  static List<Object?>? _heldNodes(Object? value) {
    final nodes = switch (value) {
      final List<Object?> list => list,
      {'value': final List<Object?> list} => list,
      _ => null,
    };
    final allNodes =
        nodes != null &&
        nodes.every((node) => node is Map && node['id'] is String);
    return allNodes ? nodes : null;
  }

  static Node _slotHolder(String id, String variable, List<Object?> nodes) =>
      Node(
        id: slotHolderId(id, variable),
        modules: {
          slotModule.name: {'variable': variable},
        },
        children: [
          for (final node in nodes)
            Node.fromJson(node! as Map<Object?, Object?>),
        ],
      );

  static Modules _withoutHeldVariables(Modules modules, List<Node> holders) {
    if (holders.isEmpty) return modules;
    final rest = {
      for (final MapEntry(:key, :value)
          in (modules[variablesModule.name] ?? const {}).entries)
        if (!holders.any((holder) => holder.slotVariable == key)) key: value,
    };
    return {
      for (final MapEntry(:key, :value) in modules.entries)
        if (key != variablesModule.name) key: value,
      if (rest.isNotEmpty) variablesModule.name: rest,
    };
  }

  static Modules _kept(Modules modules) => {
    for (final MapEntry(:key, :value) in modules.entries)
      if (value.isNotEmpty || moduleNamed(key)?.nothingWhenEmpty != true)
        key: value,
  };

  List<Map<String, Object?>> childrenAsJson() => [
    for (final child in children) child.toJson(),
  ];

  Map<String, Object?> toJson() {
    final holders = isInstance
        ? children.where((child) => child.holdsSlot).toList()
        : const <Node>[];
    final saved = holders.isEmpty
        ? modules
        : {
            ...modules,
            variablesModule.name: {
              ...?modules[variablesModule.name],
              for (final holder in holders)
                holder.slotVariable!: holder.childrenAsJson(),
            },
          };
    final own = [
      for (final child in children)
        if (!holders.contains(child)) child,
    ];
    return {
      'id': id,
      if (name.isNotEmpty) 'name': name,
      'prefab': ?prefab,
      'variant': ?variant,
      if (!transform.isFill) 'transform': transform.toJson(),
      if (_kept(saved).isNotEmpty) 'modules': _kept(saved),
      if (overrides.isNotEmpty) 'overrides': overrides,
      if (access != NodeAccess.protected) 'access': access.name,
      if (moduleAccess.isNotEmpty)
        'moduleAccess': {
          for (final MapEntry(:key, :value) in moduleAccess.entries)
            key: value.name,
        },
      if (category.isNotEmpty) 'category': category,
      if (inbox) 'inbox': true,
      if (own.isNotEmpty)
        'children': own.map((child) => child.toJson()).toList(),
    };
  }
}
