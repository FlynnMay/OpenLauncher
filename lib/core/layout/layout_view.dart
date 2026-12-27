import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher_domain/tree/tree.dart';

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
