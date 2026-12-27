import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';

@immutable
class Screen {
  const Screen({required this.id, required this.root});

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

typedef ScreenCopy = ({Screen screen, Map<String, String> renamed});

extension CopiedScreen on Screen {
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
