import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/media/media_dirs.dart';
import 'package:openlauncher/core/nodes/node_generators.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';

/// The registry: every node a pack, a generator or the user makes, with the
/// user's overrides applied, sorted by category then name.
final nodesProvider = FutureProvider<List<Node>>((ref) async {
  // Every watch before any wait: none may follow a rebuild.
  final config = ref.watch(configProvider.future);
  final packs = ref.watch(packsProvider.future);
  final generated = Future.wait([
    for (final generate in nodeGenerators) generate(ref),
  ]);
  final saved = await config;
  return arrangeNodes(
    _firstWithEachId(await generated),
    saved,
    order: Pack.categoriesOf(await packs).keys,
    fileAt: saved.pictureFiles.isEmpty ? null : await _fileAt(ref),
  );
});

/// Where an uploaded picture is. The folders never move, so they are read,
/// not watched; without them, as in a test, pictures are left unread.
Future<String Function(String id)?> _fileAt(Ref ref) async {
  try {
    final pathOf = await ref.read(mediaPathProvider.future);
    return (id) => pathOf(MediaUse.picture, id);
  } on Object {
    return null;
  }
}

List<Node> _firstWithEachId(List<List<Node>> generated) {
  final known = <String>{};
  return [
    for (final node in generated.expand((nodes) => nodes))
      if (known.add(node.id)) node,
  ];
}

/// Applies the user's overrides, then sorts: by category, those in [order]
/// first, then by name. An uploaded picture is read where [fileAt] says.
List<Node> arrangeNodes(
  List<Node> available,
  LauncherConfig config, {
  Iterable<String> order = const [],
  String Function(String id)? fileAt,
}) {
  final overridden = {
    for (final node in available)
      node.id: node.overridden(_withSafePicture(node.id, config.overrides)),
  };
  final nodes = [
    for (final own in available)
      _withPictureFile(
        _withBorrowedPicture(overridden[own.id]!, own, overridden),
        fileAt,
      ),
  ];
  _sortByCategoryThenName(nodes, available, order);
  return nodes;
}

/// Node [id]'s override; a picture in it may only be an uploaded file or
/// another node's, never a path on the TV.
Map<String, Object?>? _withSafePicture(String id, Overrides overrides) {
  final set = overrides[id];
  final variables = jsonObject(jsonObject(set?['modules'])['variables']);
  final picture = jsonObject(variables[NodePicture.icon])['value'];
  final safe =
      picture == null ||
      NodePicture.fileId(picture) != null ||
      NodePicture.borrowedFrom(picture, NodePicture.icon) != null;
  return safe
      ? set
      : withOverride(overrides, id, {
          NodePicture.icon: null,
        }, variablesModule.name)[id];
}

/// Stands in for the Resolver until the kernel step: a picture value that
/// reads another node's is filled from it, one level deep. One it cannot
/// fill is the node's [own].
Node _withBorrowedPicture(Node node, Node own, Map<String, Node> overridden) {
  final filled = <String, Object?>{};
  for (final key in const [NodePicture.icon, NodePicture.shape]) {
    final from = NodePicture.borrowedFrom(node.data[key], key);
    if (from == null) continue;
    final value = overridden[from]?.data[key];
    final followed = NodePicture.borrowedFrom(value, key) != null;
    filled[key] = value == null || followed ? own.data[key] : value;
  }
  return filled.isEmpty ? node : node.withData(filled);
}

Node _withPictureFile(Node node, String Function(String id)? fileAt) =>
    switch (NodePicture.fileId(node.data[NodePicture.icon])) {
      final id? when fileAt != null => node.withData({
        NodePicture.icon: fileAt(id),
      }),
      _ => node,
    };

/// Categories in [order], then as they first come.
void _sortByCategoryThenName(
  List<Node> nodes,
  List<Node> available,
  Iterable<String> order,
) {
  final categories = {
    ...order,
    for (final node in available) node.category,
  }.toList();
  nodes.sort((a, b) {
    if (a.category != b.category) {
      return categories
          .indexOf(a.category)
          .compareTo(categories.indexOf(b.category));
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}

/// The nodes without their values, for what only needs what they can do.
/// The same list while only values change.
final nodeShapesProvider = AsyncNotifierProvider<NodeShapes, List<Node>>(
  NodeShapes.new,
);

class NodeShapes extends AsyncNotifier<List<Node>> {
  @override
  Future<List<Node>> build() async {
    final shapes = [
      for (final node in await ref.watch(nodesProvider.future))
        node.withVars({
          for (final MapEntry(:key, :value) in node.vars.entries)
            if (key == deviceNameKey) key: value,
        }),
    ];
    final before = state.value;
    return before != null && sameNodes(before, shapes) ? before : shapes;
  }
}
