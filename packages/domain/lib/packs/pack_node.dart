import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/variables/variable.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// The category of the node a pack is.
const packCategory = 'pack';

/// The node the pack [id] is, holding its [variables] and the nodes it
/// defines.
Node packNode(
  String id,
  String name,
  List<Node> nodes, {
  Variables variables = const {},
}) => Node(
  id: id,
  name: name,
  category: packCategory,
  children: nodes,
).withVars(variables);

/// The value of each variable of [node] that has a fixed one.
Map<String, Object?> variableValuesOf(Node node) => {
  for (final MapEntry(:key, value: variable) in node.vars.entries)
    if (!variable.isConditional && variable.value != null) key: variable.value,
};

/// The variable values one [Overrides] entry gives.
Map<String, Object?> overriddenValues(Map<String, Object?>? override) =>
    variableValuesOf(const Node(id: '').overridden(override));
