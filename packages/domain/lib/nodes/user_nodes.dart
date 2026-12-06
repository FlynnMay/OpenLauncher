import 'package:openlauncher_domain/nodes/address.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/tree/tree_ids.dart';

/// The most nodes a user can make.
const maxUserNodes = 24;

/// Ids a node the user makes may not take: the words that start an address.
const reservedIds = reservedWords;

/// The user's own nodes from a save. Skips what cannot be read, duplicate
/// ids, ids that are not plain slugs and [reservedIds].
List<Node> userNodesFromJson(Object? json) {
  final used = {...reservedIds};
  return [
    if (json is List)
      for (final one in json.take(maxUserNodes))
        if (one case {'id': final String id} && final Map<Object?, Object?> json
            when id.isNotEmpty && id == slugOf(id, '') && used.add(id))
          Node.fromJson(json),
  ];
}
