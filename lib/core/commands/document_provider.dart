import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher_domain/edits/edits.dart';

final documentProvider = FutureProvider<Document>((ref) async {
  final config = await ref.watch(configProvider.future);
  final nodes = await ref.watch(nodesProvider.future);
  final prefabs = ref.watch(prefabsProvider);
  final start = (await ref.watch(packsProvider.future)).starting;
  return Document(
    layout: layoutWith(config.layout, nodes, prefabs),
    settings: config.open,
    layoutIsTheUsers: config.ownLayout,
    startingLayout: start?.starting ?? Layout.blank(),
    prefabs: prefabs,
    shippedPrefabs: ref.watch(shippedPrefabsProvider),
  );
});

extension DocumentChanges on HostLink {
  Future<int?> change(
    Document document,
    void Function(Document doc) how, {
    int? basedOn,
  }) async {
    final copy = document.copyWith();
    how(copy);
    final edit = copy.edit;
    if (edit.isEmpty) return null;
    return run(edit, basedOn: basedOn);
  }
}
