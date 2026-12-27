import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/tree/tree.dart';

Layout layoutWith(
  Layout layout,
  List<Node> nodes,
  Map<String, Prefab> prefabs,
) {
  final byId = {for (final node in nodes) node.id: node};
  return layout.withNodes(
    [
      for (final node in nodes)
        if (node.inbox) node.id,
    ],
    instance: (nodeId, id) => switch (byId[nodeId]) {
      final node? => cardFor(prefabs, node.category)?.instance(nodeId, id: id),
      null => null,
    },
    known: byId.keys.toSet(),
    names: {for (final node in nodes) node.id: node.deviceName},
  );
}

Node? instanceFor(
  String id,
  String category,
  String name,
  Layout layout,
  Map<String, Prefab> prefabs,
) => cardFor(
  prefabs,
  category,
)?.instance(id, id: layout.itemIdFor(Node.autoId(id, name)));

Node withSlotLayouts(Node instance, Map<String, Prefab> prefabs) {
  if (!instance.isInstance || instance.children.isEmpty) return instance;
  final parts = {
    for (final part in resolved(instance, prefabs).all) ?part.slotHolder: part,
  };
  const lent = [layoutModule, scrollModule, prefabRulesModule];
  return instance.copyWith(
    children: [
      for (final holder in instance.children)
        switch (parts[holder.id]) {
          final part? => holder.copyWith(
            modules: {
              for (final type in lent) type.name: ?part.values(type.name),
              slotModule.name: ?holder.values(slotModule.name),
            },
          ),
          null => holder,
        },
    ],
  );
}

Layout withSlotLayoutsIn(Layout layout, Map<String, Prefab> prefabs) =>
    layout.rebuild(
      (_, items) => [for (final item in items) withSlotLayouts(item, prefabs)],
    );

final layoutViewProvider = FutureProvider<Layout>((ref) async {
  final prefabs = ref.watch(prefabsProvider);
  final nodes = await ref.watch(nodeShapesProvider.future);
  final config = await ref.watch(configProvider.future);
  return layoutWith(
    withOverlayInstances(config.layout, prefabs),
    nodes,
    prefabs,
  );
});
