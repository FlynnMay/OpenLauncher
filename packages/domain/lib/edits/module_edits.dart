import 'dart:convert';
import 'dart:math';

import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/tree/tree.dart';

Node withAdded(Node node, ModuleType type) {
  var next = node;
  for (final need in type.needs) {
    if (moduleNamed(need) case final needed? when !next.added(need)) {
      next = withAdded(next, needed);
    }
  }
  return type == layoutModule
      ? withMode(next, LayoutMode.flow)
      : next.withModule(type.name, type.starter);
}

Node withRemoved(Node node, ModuleType type) => switch (type) {
  layoutModule => withoutLayout(node),
  overlayModule => withoutOverlay(node),
  _ => node.withModule(type.name, null),
};

List<String> needing(Node node, ModuleType type) => [
  for (final other in moduleTypes)
    if (node.added(other.name) && other.needs.contains(type.name)) other.label,
];

Node withoutLayout(Node container) {
  final children = container.children;
  final transforms = <NodeTransform?>[];
  if (container.mode.inLine) {
    final count = children.where((child) => !child.isOverlay).length;
    var index = 0;
    for (final child in children) {
      if (child.isOverlay) {
        transforms.add(null);
        continue;
      }
      final (from, to) = (index / count, (index + 1) / count);
      index++;
      transforms.add(
        container.mode == LayoutMode.row
            ? NodeTransform(minX: from, maxX: to)
            : NodeTransform(minY: from, maxY: to),
      );
    }
  } else {
    final columns = container.reach;
    final placed = placeItems(children, columns, container.mode);
    final rows = placed.fold(1.0, (most, cell) => max(most, cell.y + cell.h));
    for (final (index, child) in children.indexed) {
      final cell = placed[index];
      transforms.add(
        child.isOverlay
            ? null
            : NodeTransform(
                minX: cell.x / columns,
                minY: cell.y / rows,
                maxX: (cell.x + cell.w) / columns,
                maxY: (cell.y + cell.h) / rows,
              ),
      );
    }
  }
  return container
      .withModule(layoutModule.name, null)
      .copyWith(
        children: [
          for (final (index, child) in children.indexed)
            switch (transforms[index]) {
              final transform? =>
                child
                    .withModule(sizingModule.name, null)
                    .copyWith(transform: transform),
              null => child,
            },
        ],
      );
}

Node withSwitch(
  Node node,
  ModuleType type,
  bool on,
  Map<String, Prefab> prefabs,
) {
  if (!node.isInstance || type.instanceOwned) {
    return node.withValue(type.name, enabledKey, on ? null : false);
  }
  final inherited = !resolved(
    node.withValue(type.name, enabledKey, null),
    prefabs,
  ).isOff(type.name);
  return _tidied(
    node.withValue(type.name, enabledKey, on == inherited ? null : on),
    type,
    prefabs,
  );
}

Node withInstanceValue(
  Node instance,
  ModuleType type,
  String key,
  Object? value,
  Map<String, Prefab> prefabs,
) {
  final own = _tidied(instance.withValue(type.name, key, null), type, prefabs);
  final base = resolved(own, prefabs).modules[type.name] ?? const {};
  if (value == null) {
    if (!base.containsKey(key)) return own;
    final field = type.fields.where((field) => field.key == key).firstOrNull;
    return instance.withValue(type.name, key, field?.defaultValue ?? '');
  }
  return jsonEncode(base[key]) == jsonEncode(value)
      ? own
      : instance.withValue(type.name, key, value);
}

Node withInherited(
  Node instance,
  ModuleType type,
  String key,
  Map<String, Prefab> prefabs,
) => _tidied(instance.withValue(type.name, key, null), type, prefabs);

Node _tidied(Node instance, ModuleType type, Map<String, Prefab> prefabs) {
  if (instance.modules[type.name]?.isEmpty != true) return instance;
  final bare = instance.withModule(type.name, null);
  return resolved(bare, prefabs).added(type.name) ? bare : instance;
}
