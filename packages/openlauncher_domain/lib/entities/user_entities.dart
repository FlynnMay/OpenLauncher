import 'package:openlauncher_domain/entities/entity_node.dart';
import 'package:openlauncher_domain/layout/layout_ids.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_names.dart';

/// The most entities a user can make.
const maxUserEntities = 24;

/// Ids an entity the user makes may not take: the words that start an
/// address.
const reservedIds = reservedWords;

/// The user's own nodes from a save. Skips what cannot be read, duplicate
/// ids, ids that are not plain slugs and [reservedIds].
List<Node> userNodesFromJson(Object? json) {
  final used = {...reservedIds};
  return [
    if (json is List)
      for (final one in json.take(maxUserEntities))
        if (nodeFromEntityJson(one) case final node?
            when node.id == slugOf(node.id, '') && used.add(node.id))
          node,
  ];
}
