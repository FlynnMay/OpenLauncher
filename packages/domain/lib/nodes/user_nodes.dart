import 'package:openlauncher_domain/nodes/address.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/tree/tree_ids.dart';

const maxUserNodes = 24;

const reservedIds = reservedWords;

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
