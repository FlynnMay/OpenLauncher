import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

class VisibilityModule extends ModuleType {
  const VisibilityModule()
    : super(
        'visibility',
        'Visibility',
        mandatory: true,
        fields: const [
          Field('visible', 'Visible', FieldType.template, defaultValue: true),
          Field('keep', 'Keep space when hidden', FieldType.toggle),
        ],
      );

  static bool _default(String key, Object? value) => switch (key) {
    'visible' => value == true,
    'keep' => value == false,
    _ => false,
  };

  @override
  ModuleValues merge(ModuleValues under, ModuleValues over) => {
    for (final MapEntry(:key, :value) in mergeValues(under, over).entries)
      if (!_default(key, value)) key: value,
  };
}

const visibilityModule = VisibilityModule();

extension NodeVisibility on Node {
  ModuleValues get _visibility => values(visibilityModule.name) ?? const {};

  bool get hidden => _visibility['visible'] == false;

  String? get visibleWhen => switch (_visibility['visible']) {
    final String expression when expression.isNotEmpty => expression,
    _ => null,
  };

  bool get keep => _visibility['keep'] == true;

  Node withVisible(Object? visible) => _visibilityWith(
    'visible',
    visible == true || visible == '' ? null : visible,
  );

  Node withKeep(bool keep) => _visibilityWith('keep', keep ? true : null);

  Node _visibilityWith(String key, Object? value) {
    final next = {..._visibility, key: value}
      ..removeWhere((_, value) => value == null);
    return withModule(visibilityModule.name, next.isEmpty ? null : next);
  }
}
