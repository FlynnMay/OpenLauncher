import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/variables/variable.dart';

const packCategory = 'pack';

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

Map<String, Object?> variableValuesOf(Node node) => {
  for (final MapEntry(:key, value: variable) in node.vars.entries)
    if (!variable.isConditional && variable.value != null) key: variable.value,
};

Map<String, Object?> overriddenValues(Map<String, Object?>? override) =>
    variableValuesOf(const Node(id: '').overridden(override));
