import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/variables/variable.dart';

class VariablesModule extends ModuleType {
  const VariablesModule() : super('variables', 'Variables');

  @override
  ModuleValues merge(ModuleValues under, ModuleValues over) => {
    ...under,
    for (final MapEntry(key: name, :value) in over.entries)
      if (name == enabledKey)
        name: value
      else if (value != null)
        name: Variable.fromJson(value)
            .over(
              under.containsKey(name) ? Variable.fromJson(under[name]) : null,
            )
            .toJson(),
  };
}

const variablesModule = VariablesModule();

final _parsed = Expando<Variables>();

extension NodeVariables on Node {
  Variables get vars => switch (values(variablesModule.name)) {
    final values? => _parsed[values] ??= variablesFromJson(values),
    null => const {},
  };

  Node withVars(Variables vars) => withModule(
    variablesModule.name,
    vars.isEmpty ? null : variablesToJson(vars),
  );

  Map<String, Object?> get variableValues => {
    for (final MapEntry(:key, value: variable) in vars.entries)
      if (!variable.isConditional && variable.value != null)
        key: variable.value,
  };

  Iterable<String> get handed => handedWith(const {});

  Iterable<String> handedWith(Map<String, Object?> runtime) => [
    for (final MapEntry(key: name, value: variable) in vars.entries)
      if (variable.type == VarType.entity)
        if (runtime.containsKey(name) ? runtime[name] : variable.value
            case final String id when id.isNotEmpty)
          id,
  ];
}
