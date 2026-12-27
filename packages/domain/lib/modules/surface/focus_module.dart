import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

class FocusModule extends ModuleType {
  const FocusModule()
    : super(
        'focus',
        'Focus',
        fields: const [
          Field(
            'scale',
            'Focused size %',
            FieldType.number,
            defaultValue: defaultScale,
            min: 100,
            max: 150,
          ),
          Field('target', 'Shows the focus', FieldType.text),
          Field('bare', 'Bare frame', FieldType.template, defaultValue: 'true'),
        ],
      );

  static const defaultScale = 108;
}

const focusModule = FocusModule();

extension NodeFocus on Node {
  ModuleValues get _focus => values(focusModule.name) ?? const {};

  bool get focusable => has(focusModule.name);

  double get focusScale => switch (_focus['scale']) {
    final num percent => percent / 100,
    _ => FocusModule.defaultScale / 100,
  };

  String? get focusTarget => switch (_focus['target']) {
    final String id when id.isNotEmpty => id,
    _ => null,
  };

  Object? get focusBare => _focus['bare'] ?? true;
}
