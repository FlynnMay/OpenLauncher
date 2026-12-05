import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/commands/commands_interface.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher_domain/edits/edits.dart';

/// The document as it stands; never changed itself, only copies are.
final documentProvider = FutureProvider<Document>((ref) async {
  final config = await ref.watch(configProvider.future);
  final nodes = await ref.watch(nodesProvider.future);
  final prefabs = ref.watch(prefabsProvider);
  return Document(
    layout: layoutWith(config.layout, nodes, prefabs),
    settings: config.open,
    layoutIsTheUsers: config.ownLayout,
    startingLayout: (await ref.watch(startingLayoutProvider.future)).layout,
    prefabs: prefabs,
    shippedPrefabs: ref.watch(shippedPrefabsProvider),
  );
});

extension DocumentChanges on Commands {
  /// Runs what [how] did to a copy of [document]; null if it did nothing.
  Future<int?> change(
    Document document,
    void Function(Document doc) how, {
    String session = launcherSession,
    int? basedOn,
  }) async {
    final copy = document.copyWith();
    how(copy);
    final edit = copy.edit;
    if (edit.isEmpty) return null;
    return run(edit, session: session, basedOn: basedOn);
  }
}
