import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';

/// One screen: a tree of nodes under [root], which fills it.
@immutable
class Screen {
  const Screen({required this.id, required this.root});

  /// A screen with an empty root container.
  Screen.empty(this.id) : root = _emptyRoot(id);

  final String id;

  final Node root;

  static String rootId(String screenId) => '$screenId/root';

  static Node _emptyRoot(String id) => Node.layout(
    id: rootId(id),
    mode: LayoutMode.grid,
    columns: LayoutModule.globalColumns,
  );

  Screen withRoot(Node root) => Screen(id: id, root: root);

  /// The node [reference] names on this screen: one of that id, else this
  /// screen's own copy of it (see [copied]). A prefab can name a node of the
  /// screen it is on without knowing which screen that is.
  Node? find(String reference) {
    Node? copy;
    for (final node in root.all) {
      if (node.id == reference) return node;
      if (node.id == '$id/$reference') copy = node;
    }
    return copy;
  }

  factory Screen.fromJson(Map<Object?, Object?> json) {
    final id = jsonRequired<String>(json, 'id');
    return Screen(
      id: id,
      root: switch (jsonOptional<Map<Object?, Object?>>(json, 'root')) {
        final container? => Node.fromJson(container),
        null => _emptyRoot(id),
      },
    );
  }

  Map<String, Object?> toJson() => {'id': id, 'root': root.toJson()};
}

/// Which screen the launcher opens on: [screen], or the one shown last if it
/// should [remember] and there is one.
@immutable
class Startup {
  const Startup(this.screen, {this.remember = false});

  final String screen;
  final bool remember;

  factory Startup.fromJson(Object? json) => switch (json) {
    {'screen': final String screen} => Startup(
      screen,
      remember: json['remember'] == true,
    ),
    _ => const Startup(''),
  };

  Map<String, Object?> toJson() => {
    'screen': screen,
    if (remember) 'remember': true,
  };

  @override
  bool operator ==(Object other) =>
      other is Startup && other.screen == screen && other.remember == remember;

  @override
  int get hashCode => Object.hash(screen, remember);
}

/// A copy of a screen: new nodes, with ids under the new screen's.
typedef ScreenCopy = ({Screen screen, Map<String, String> renamed});

extension CopiedScreen on Screen {
  /// This screen as [newId]. Every node gets an id of the form `newId/name`,
  /// and what names one of them (an `of` argument, an entity variable) names
  /// the new node. Prefabs stay shared; what they name resolves by [find].
  ScreenCopy copied(String newId) {
    final renamed = <String, String>{};
    String named(String old) {
      final local = old.startsWith('$id/') ? old.substring(id.length + 1) : old;
      return renamed.putIfAbsent(old, () => '$newId/$local');
    }

    void collect(Object? json) {
      switch (json) {
        case final Map<Object?, Object?> map:
          if (map['id'] case final String old) named(old);
          map.values.forEach(collect);
        case final List<Object?> list:
          list.forEach(collect);
      }
    }

    Object? rewrite(Object? json) => switch (json) {
      final Map<Object?, Object?> map => {
        for (final MapEntry(:key, :value) in map.entries)
          key: switch (value) {
            final String text
                when key == 'id' ||
                    key == 'of' ||
                    (key == 'value' && map['type'] == 'entity') =>
              renamed[text] ?? text,
            _ => rewrite(value),
          },
      },
      final List<Object?> list => [for (final one in list) rewrite(one)],
      _ => json,
    };

    final json = root.toJson();
    renamed[root.id] = Screen.rootId(newId);
    collect(json);
    final copy = Node.fromJson(rewrite(json)! as Map<Object?, Object?>);
    return (screen: Screen(id: newId, root: copy), renamed: renamed);
  }
}
