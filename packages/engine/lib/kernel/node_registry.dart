import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/pack_nodes.dart';

final nodesProvider = FutureProvider<List<Node>>((ref) async {
  if (await ref.watch(observedReportProvider.future) case final observed?) {
    return observed.nodes;
  }
  final config = ref.watch(configProvider.future);
  final packs = ref.watch(packsProvider.future);
  final generated = Future.wait([
    for (final generate in nodeGenerators) generate(ref),
  ]);
  final saved = await config;
  return arrangeNodes(
    _firstWithEachId(await generated),
    saved,
    order: (await packs).categories.keys,
    fileAt: saved.pictureFiles.isEmpty ? null : await _fileAt(ref),
  );
});

Future<String Function(String id)?> _fileAt(Ref ref) async {
  try {
    final pathOf = await ref.read(fileAddressProvider.future);
    return (id) => pathOf(FileUse.picture, id);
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

Map<String, Object?>? _withSafePicture(String id, Overrides overrides) {
  final set = overrides[id];
  final picture = overrides.variableValues(id)[NodePicture.icon];
  final safe =
      picture == null ||
      NodePicture.fileId(picture) != null ||
      NodePicture.borrowedFrom(picture, NodePicture.icon) != null;
  return safe
      ? set
      : overrides.withValues(id, {
          NodePicture.icon: null,
        }, module: variablesModule.name)[id];
}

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

typedef NodeGenerator = Future<List<Node>> Function(Ref ref);

final List<NodeGenerator> nodeGenerators = [
  (ref) => ref.watch(packNodesProvider.future),
  (ref) => ref.watch(configProvider.selectAsync((config) => config.nodes)),
];
