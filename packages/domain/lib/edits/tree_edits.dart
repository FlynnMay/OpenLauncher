import 'dart:math';

import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';

class Drop {
  const Drop(
    this.container, {
    this.before,
    this.x,
    this.y,
    this.rect,
    this.size,
  });

  factory Drop.fromJson(Json json) => Drop(
    jsonRequired<String>(json, 'container'),
    before: jsonOptional<String>(json, 'before'),
    x: jsonOptional<num>(json, 'x')?.toDouble(),
    y: jsonOptional<num>(json, 'y')?.toDouble(),
    rect: Box.fromJson(json['rect']),
    size: Extent.fromJson(json['size']),
  );

  final String container;
  final String? before;
  final double? x, y;
  final Box? rect;
  final Extent? size;

  Map<String, Object?> toJson() => {
    'container': container,
    if (before != null) 'before': before,
    if (x != null) 'x': x,
    if (y != null) 'y': y,
    if (rect != null) 'rect': rect!.toJson(),
    if (size != null) 'size': size!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is Drop &&
      other.container == container &&
      other.before == before &&
      other.x == x &&
      other.y == y &&
      other.rect == rect &&
      other.size == size;

  @override
  int get hashCode => Object.hash(container, before, x, y, rect, size);
}

Node placedAt(Node item, Box rect, Extent size) => item.copyWith(
  transform: item.transform.isFill
      ? NodeTransform.atBox(rect)
      : item.transform.coveringBox(rect, size),
);

Node withAnchors(
  Node item,
  (double, double) x,
  (double, double) y,
  Extent size,
) => item.copyWith(
  transform: NodeTransform(
    minX: x.$1,
    maxX: x.$2,
    minY: y.$1,
    maxY: y.$2,
  ).coveringBox(item.transform.boxIn(size), size),
);

typedef FoundContainer = ({
  Screen screen,
  Node container,
  Node? overlay,
  int depth,
});

FoundContainer? findContainer(Layout layout, String id) {
  FoundContainer? inside(
    Screen screen,
    Node container,
    Node? overlay,
    int depth,
  ) {
    if (container.isOverlay) (overlay, depth) = (container, 1);
    if (container.id == id && container.isInstance) {
      return switch (container.children.firstOrNull) {
        final holder? => (
          screen: screen,
          container: holder,
          overlay: overlay,
          depth: depth,
        ),
        null => null,
      };
    }
    if (container.id == id) {
      return (
        screen: screen,
        container: container,
        overlay: overlay,
        depth: depth,
      );
    }
    for (final inner in container.children) {
      final deeper = container.isInstance ? depth : depth + 1;
      if (inside(screen, inner, overlay, deeper) case final found?) {
        return found;
      }
    }
    return null;
  }

  for (final screen in layout.screens) {
    if (inside(screen, screen.root, null, 1) case final found?) return found;
  }
  return null;
}

int _deepest(Node container) =>
    1 +
    container.children.fold(
      0,
      (most, inner) => inner.isContainer && !inner.isOverlay
          ? max(most, _deepest(inner))
          : most,
    );

String? refusal(Layout layout, Node item, String containerId) {
  final found = findContainer(layout, containerId);
  if (found == null) return 'That layout is gone.';
  if (!item.isContainer) return null;
  if (item.containers.any((container) => container.id == containerId)) {
    return 'A layout cannot go inside itself.';
  }
  if (found.depth + _deepest(item) > Node.maxDepth) {
    return 'Layouts can be nested ${Node.maxDepth - 1} deep.';
  }
  return null;
}

List<Node> settle(List<Node> items, int columns, {String? fixed}) {
  if (items.any((item) => item.isOverlay)) {
    final rest = settle(
      [
        for (final item in items)
          if (!item.isOverlay) item,
      ],
      columns,
      fixed: fixed,
    ).iterator;
    return [
      for (final item in items)
        item.isOverlay ? item : (rest..moveNext()).current,
    ];
  }
  final taken = <(int, int)>{};
  final settled = <String, Node>{};
  int wide(Node item) => item.w.round().clamp(1, columns);
  int tall(Node item) => max(1, item.h.round());
  bool free(Node item, int x, int y) {
    if (x < 0 || y < 0 || x + wide(item) > columns) return false;
    for (var row = y; row < y + tall(item); row++) {
      for (var column = x; column < x + wide(item); column++) {
        if (taken.contains((column, row))) return false;
      }
    }
    return true;
  }

  void take(Node item, int x, int y) {
    for (var row = y; row < y + tall(item); row++) {
      for (var column = x; column < x + wide(item); column++) {
        taken.add((column, row));
      }
    }
    settled[item.id] = item.sized(
      wide(item) * 1.0,
      tall(item) * 1.0,
      x: x * 1.0,
      y: y * 1.0,
    );
  }

  for (final item in items) {
    if (item.id != fixed) continue;
    take(
      item,
      (item.x?.round() ?? 0).clamp(0, columns - wide(item)),
      max(0, item.y?.round() ?? 0),
    );
  }
  final homeless = <Node>[];
  for (final item in items) {
    if (settled.containsKey(item.id)) continue;
    final x = item.x?.round(), y = item.y?.round();
    if (x != null && y != null && free(item, x, y)) {
      take(item, x, y);
    } else {
      homeless.add(item);
    }
  }
  for (final item in homeless) {
    final picky = item.x != null && item.y != null;
    final wantX = item.x?.round() ?? 0, wantY = item.y?.round() ?? 0;
    ({int x, int y, int distance})? best;
    for (var y = 0; best == null || y <= best.y + best.distance; y++) {
      for (var x = 0; x + wide(item) <= columns; x++) {
        if (!free(item, x, y)) continue;
        final distance = picky
            ? (x - wantX).abs() + (y - wantY).abs()
            : y * columns + x;
        if (best == null || distance < best.distance) {
          best = (x: x, y: y, distance: distance);
        }
      }
      if (!picky && best != null) break;
    }
    take(item, best.x, best.y);
  }
  return [for (final item in items) settled[item.id]!];
}

Layout _rebuilt(
  Layout layout,
  List<Node> Function(Node container, List<Node> items) change, {
  Set<String>? removed,
  Node? added,
}) {
  final next = layout.rebuild(change, removed: removed);
  return added == null
      ? next
      : next.withContainer(
          next.start.root.id,
          (root) => root.copyWith(children: [...root.children, added]),
        );
}

Layout dropItem(Layout layout, Node item, Drop drop, {Node? opens}) {
  final found = findContainer(layout, drop.container)!;
  final target = found.container;
  final columns = target.reach * 1.0;
  final w = min(max(1.0, item.w.roundToDouble()), columns);
  final h = item.h.roundToDouble().clamp(1.0, SizingModule.maxRows * 1.0);

  List<Node> into(List<Node> items) {
    switch (target.mode) {
      case LayoutMode.flow:
        final index = items.indexWhere((other) => other.id == drop.before);
        return [...items]
          ..insert(index < 0 ? items.length : index, item.sized(w, h));
      case LayoutMode.row || LayoutMode.column:
        final index = items.indexWhere((other) => other.id == drop.before);
        return [...items]..insert(index < 0 ? items.length : index, item);
      case LayoutMode.grid:
        return settle(
          [...items, item.sized(w, h, x: drop.x, y: drop.y)],
          target.reach,
          fixed: drop.x == null ? null : item.id,
        );
      case LayoutMode.free:
        return [
          ...items,
          switch ((drop.rect, drop.size)) {
            (final rect?, final size?) => placedAt(item, rect, size),
            _ => item.copyWith(
              transform: NodeTransform.atBox(const Box.fromLTWH(0, 0, 160, 90)),
            ),
          },
        ];
    }
  }

  return _rebuilt(
    layout,
    (container, items) {
      final rest = [
        for (final other in items)
          if (other.id != item.id) other,
      ];
      return container.id == target.id ? into(rest) : rest;
    },
    added: opens,
    removed: {...layout.removed}..removeAll(item.handed),
  );
}

Layout removeItem(Layout layout, String id) {
  final gone = [
    for (final item in layout.all)
      if (item.id == id) ...item.all,
  ];
  final handed = layout.node(id) != null;
  final rest = _rebuilt(
    layout,
    (_, items) => [
      for (final item in items)
        if (item.id != id &&
            !(handed && item.isInstance && item.handed.contains(id)))
          item,
    ],
  );
  final placed = placedCounts(rest);
  return rest.copyWith(
    removed: {
      ...rest.removed,
      for (final item in gone)
        for (final source in item.handed)
          if (!placed.containsKey(source) && rest.node(source) == null) source,
    },
  );
}

typedef Found = ({Node item, Node parent, Screen screen, Node? overlay});

List<Found> findItems(Layout layout, Set<String> ids) {
  final found = <Found>[];
  void under(Screen screen, Node container, Node? overlay) {
    final inside = container.isOverlay ? container : overlay;
    for (final item in container.children) {
      if (ids.contains(item.id)) {
        found.add((
          item: item,
          parent: container,
          screen: screen,
          overlay: inside,
        ));
      }
    }
    for (final item in container.children) {
      if (!item.isInstance) under(screen, item, inside);
      if (item.isInstance) {
        for (final holder in item.children) {
          under(screen, holder, item.isOverlay ? item : inside);
        }
      }
    }
  }

  for (final screen in layout.screens) {
    under(screen, screen.root, null);
  }
  return found;
}

Layout changeItems(
  Layout layout,
  Set<String> ids,
  Node Function(Node item, Node parent) change,
) => _rebuilt(
  layout,
  (container, items) => [
    for (final item in items)
      ids.contains(item.id) ? change(item, container) : item,
  ],
);

Node withSizing(Node node, Node parent, String key, double? value) {
  double fit(double length, double most) =>
      length.roundToDouble().clamp(1, most);
  switch (key) {
    case 'flex' || 'aspect':
      return node.withValue(sizingModule.name, key, value ?? 0);
    case 'w' || 'h':
      final wide = fit(
        key == 'w' ? value ?? node.w : node.w,
        parent.reach * 1.0,
      );
      return node.sized(
        wide,
        fit(key == 'h' ? value ?? node.h : node.h, SizingModule.maxRows * 1.0),
        x: node.x?.clamp(0, parent.reach - wide).toDouble(),
        y: node.y,
      );
    default:
      final placed = value != null && parent.mode != LayoutMode.flow;
      return placed
          ? node.sized(
              node.w,
              node.h,
              x: key == 'x' ? value : node.x ?? 0,
              y: key == 'y' ? value : node.y ?? 0,
            )
          : node.sized(node.w, node.h);
  }
}

Node withRule(Node container, String module, String key, Object? value) =>
    switch ((module, key)) {
      ('layout', 'mode') => withMode(
        container,
        LayoutMode.values.asNameMap()[value] ?? LayoutMode.flow,
      ),
      ('layout', 'columns') => withColumns(
        container,
        value is num ? value.toInt() : LayoutModule.defaultColumns,
      ),
      ('scroll', 'across') when value != true && !container.mode.inLine =>
        withColumns(container.withValue(module, key, null), container.columns),
      ('overlay', 'width' || 'height') when value == OverlayModule.fill =>
        container.withValue(module, key, 'fill'),
      _ => container.withValue(module, key, value == '' ? null : value),
    };

Node withoutOverlay(Node container) {
  final back = container.withModule(overlayModule.name, null);
  if (!container.isDocked) return back;
  return back.triggered({
    for (final MapEntry(:key, :value) in container.on.entries)
      if (key == Trigger.press || key == Trigger.hold) key: value,
  });
}

Node withMode(Node container, LayoutMode mode) {
  final laid = container.withValue(layoutModule.name, 'mode', mode.name);
  if (mode.inLine) return laid;
  final placed = container.mode != LayoutMode.free
      ? placeItems(container.children, container.reach, container.mode)
      : [
          for (final child in container.children)
            switch (child.transform.boxIn(const Extent(960, 540))) {
              final rect => Placement(rect.left, rect.top, 1, 1),
            },
        ];
  double size(double value) => max(1.0, value.roundToDouble());
  final List<Node> items;
  if (mode == LayoutMode.flow) {
    final order = [for (var i = 0; i < placed.length; i++) i]
      ..sort((a, b) {
        final rows = placed[a].y.compareTo(placed[b].y);
        return rows != 0 ? rows : placed[a].x.compareTo(placed[b].x);
      });
    items = [
      for (final index in order)
        container.children[index].sized(
          size(container.children[index].w),
          size(container.children[index].h),
        ),
    ];
  } else {
    items = [
      for (final (index, item) in container.children.indexed)
        item.sized(
          size(item.w),
          size(item.h),
          x: container.mode == LayoutMode.free ? null : placed[index].x,
          y: container.mode == LayoutMode.free ? null : placed[index].y,
        ),
    ];
  }
  return laid.copyWith(
    children: mode == LayoutMode.grid ? settle(items, laid.reach) : items,
  );
}

Node withColumns(Node container, int columns) {
  final set = container.withValue(layoutModule.name, 'columns', columns);
  if (container.scrollsAcross) return set;
  final items = [
    for (final item in container.children)
      () {
        final w = min(item.w, columns * 1.0);
        return item.sized(
          w,
          item.h,
          x: item.x?.clamp(0, columns - w).toDouble(),
          y: item.y,
        );
      }(),
  ];
  return set.copyWith(
    children: container.mode == LayoutMode.grid
        ? settle(items, columns)
        : items,
  );
}

const dockEdges = ['left', 'right', 'top', 'bottom'];

Node? dockedOn(Layout layout, String edge) =>
    layout.docked.where((container) => container.dock == edge).firstOrNull;

List<String> freeEdges(Layout layout) => [
  for (final edge in dockEdges)
    if (dockedOn(layout, edge)?.isEmpty ?? true) edge,
];

String? edgeNear(
  double x,
  double y,
  double width,
  double height,
  Iterable<String> among, {
  double reach = 90,
}) {
  String? nearest;
  var least = reach;
  for (final edge in among) {
    final away = switch (edge) {
      'left' => x,
      'right' => width - x,
      'top' => y,
      'bottom' => height - y,
      _ => double.infinity,
    };
    if (away <= least) {
      nearest = edge;
      least = away;
    }
  }
  return nearest;
}

Layout withInbox(Layout layout, String containerId) =>
    layout.copyWith(inbox: containerId);

Map<String, int> placedCounts(Layout layout) {
  final counts = <String, int>{};
  for (final item in layout.items) {
    for (final source in item.handed) {
      counts[source] = (counts[source] ?? 0) + 1;
    }
  }
  return counts;
}

Node withPressable(Node item, Triggers on) {
  final next = item.withModule(triggersModule.name, triggersToJson(on));
  final presses = [
    Trigger.press,
    Trigger.hold,
  ].any((trigger) => on[trigger]?.isNotEmpty ?? false);
  return presses && !next.added(focusModule.name)
      ? next.withModule(focusModule.name, const {})
      : next;
}
