import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/variables/variable.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// The fields the user fills in for a pack's [variables], by name. A variable
/// that is hidden, conditional or of a type no pack field holds has none.
/// [library] has the premade fields they may be typed as.
Map<String, FieldSpec> fieldsOfVariables(
  Variables variables, {
  FieldLibrary library = const FieldLibrary(),
  String pack = '',
}) => {
  for (final MapEntry(:key, value: variable) in variables.entries)
    if (variable.exposed && !variable.isConditional)
      key: ?FieldSpec.fromJson(
        _fieldJson(variable),
        library: library,
        pack: pack,
      ),
};

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

Map<String, Object?>? _fieldJson(Variable variable) {
  final type = switch (variable.type) {
    VarType.any || VarType.text => FieldType.text.name,
    VarType.number => FieldType.number.name,
    VarType.bool => FieldType.toggle.name,
    VarType.field => variable.field,
    VarType.colour || VarType.entity || VarType.nodes => null,
  };
  if (type == null) return null;
  return {
    'type': type,
    if (variable.type == VarType.number) 'decimal': true,
    if (variable.required) 'required': true,
    'default': ?variable.value,
  };
}
