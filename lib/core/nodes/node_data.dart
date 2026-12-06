import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/nodes/nodes_provider.dart';
import 'package:openlauncher/core/sources/source_rows.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';

/// What `{{<id>...}}` reads for a registry node: its label, id, category
/// and static values, with what its source reads on top. Null if unknown.
final nodeDataProvider = Provider.autoDispose.family<Object?, String>((
  ref,
  id,
) {
  final node = ref.watch(
    nodesProvider.select((nodes) => nodes.value?.byId(id)),
  );
  if (node == null) return null;
  final own = switch (node.source?.at(node.id)) {
    null => null,
    final at => ref.watch(sourceValueProvider(at)).value,
  };
  return nodeDataFrom(node, own);
});

/// What `{{<id>...}}` reads for [node] whose source answered [own].
Object? nodeDataFrom(Node node, Object? own) => switch (own) {
  null => {
    'text': node.name,
    'id': node.id,
    'label': node.name,
    'category': node.category,
    ...node.data,
  },
  final Map<Object?, Object?> parts => {
    'text': node.name,
    'id': node.id,
    'label': node.name,
    'category': node.category,
    ...node.data,
    ...parts,
  },
  // A user value can be any JSON.
  _ => own,
};
