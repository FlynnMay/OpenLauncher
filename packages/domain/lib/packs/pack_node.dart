import 'package:openlauncher_domain/nodes/node.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// The category of the node a pack is.
const packCategory = 'pack';

/// The node the pack [id] is, holding the nodes it defines.
Node packNode(String id, String name, List<Node> nodes) =>
    Node(id: id, name: name, category: packCategory, children: nodes);
