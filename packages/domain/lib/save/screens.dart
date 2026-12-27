import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/save/migration.dart';
import 'package:openlauncher_domain/tree/tree.dart';

@immutable
class Layout {
  const Layout({
    required this.screens,
    required this.inbox,
    this.removed = const {},
    this.startup = const Startup(''),
  });

  static const homeId = 'home';

  factory Layout.blank() => Layout(
    inbox: Screen.rootId(homeId),
    screens: [Screen.empty(homeId)],
    startup: const Startup(homeId),
  );

  final List<Screen> screens;

  final Startup startup;

  final String inbox;

  final Set<String> removed;

  Screen get start => screen(startup.screen) ?? screens.first;

  Screen? screen(String id) {
    for (final screen in screens) {
      if (screen.id == id) return screen;
    }
    return null;
  }

  Iterable<Node> get all => screens.expand((screen) => screen.root.all);

  Iterable<Node> get items => all.where((item) => !item.isContainer);

  Iterable<Node> get docked =>
      start.root.all.where((container) => container.isDocked);

  Iterable<Node> get opening => all.where((node) => node.isOverlay);

  Node? container(String id) => all
      .where((container) => !container.isInstance && container.id == id)
      .firstOrNull;

  Node? find(String id) => all.where((node) => node.id == id).firstOrNull;

  Node? node(String id) => all
      .where((node) => node.id == id && (node.isContainer || node.isInstance))
      .firstOrNull;

  factory Layout.fromJson(Map<Object?, Object?> saved) {
    final json = migrateLayout(saved);
    return Layout(
      screens: jsonList(json, 'screens', Screen.fromJson),
      inbox: jsonOptional<String>(json, 'inbox') ?? '',
      removed: {
        ...?jsonOptional<List<Object?>>(json, 'removed')?.whereType<String>(),
      },
      startup: Startup.fromJson(json['startup']),
    );
  }

  Map<String, Object?> toJson() => {
    'v': saveVersion,
    'inbox': inbox,
    'removed': removed.toList(),
    'startup': startup.toJson(),
    'screens': [for (final screen in screens) screen.toJson()],
  };

  Layout copyWith({
    List<Screen>? screens,
    String? inbox,
    Set<String>? removed,
    Startup? startup,
  }) => Layout(
    screens: screens ?? this.screens,
    inbox: inbox ?? this.inbox,
    removed: removed ?? this.removed,
    startup: startup ?? this.startup,
  );

  Layout rebuild(
    List<Node> Function(Node container, List<Node> items) change, {
    Set<String>? removed,
    String? screen,
  }) => copyWith(
    removed: removed,
    screens: [
      for (final one in screens)
        screen == null || one.id == screen
            ? one.withRoot(one.root.rebuild(change))
            : one,
    ],
  );

  Layout withContainer(String id, Node Function(Node container) change) {
    Node mapped(Node container) => container.id == id
        ? change(container)
        : container.copyWith(
            children: [for (final child in container.children) mapped(child)],
          );
    return copyWith(
      screens: [
        for (final screen in screens) screen.withRoot(mapped(screen.root)),
      ],
    );
  }

  Layout without(Set<String> nodeIds, {String? screen}) => rebuild(
    (_, items) => [
      for (final item in items)
        if (!item.handed.any(nodeIds.contains)) item,
    ],
    screen: screen,
    removed: {...removed, ...nodeIds},
  );

  Layout withAdded(Node item, String containerId) => rebuild(
    (container, items) =>
        container.id == containerId ? [...items, item] : items,
    removed: {...removed}..removeAll(item.handed),
  );
}
