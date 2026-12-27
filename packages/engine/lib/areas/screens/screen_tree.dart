import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';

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
