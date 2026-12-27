import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

const prefabRulesModule = ModuleType('prefabRules', 'Prefab rules');

extension NodePrefabRules on Node {
  Map<String, Map<String, Object?>> get prefabRules =>
      overridesFromJson(values(prefabRulesModule.name));

  Node withPrefabRules(Map<String, Map<String, Object?>> rules) =>
      withModule(prefabRulesModule.name, rules.isEmpty ? null : rules);

  Node underRule(Map<String, Object?>? rule) => rule == null
      ? this
      : copyWith(
          variant: switch (rule['variant']) {
            final String variant => variant,
            _ => variant,
          },
          overrides: overridesOver(
            overrides,
            overridesFromJson(rule['overrides']),
          ),
        );
}
