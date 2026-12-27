import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

const slotModule = ModuleType(
  'slot',
  'Slot',
  use: ModuleUse.inPrefab,
  fields: [Field('variable', 'Variable', FieldType.text)],
);

String slotHolderId(String instance, String variable) => '$instance#$variable';

extension NodeSlot on Node {
  String? get slotVariable => switch (values(slotModule.name)?['variable']) {
    final String name when name.isNotEmpty => name,
    _ => null,
  };

  String? get slotHolder => switch (values(slotModule.name)?['holder']) {
    final String id => id,
    _ => null,
  };

  bool get holdsSlot => id.contains('#') && slotVariable != null;

  Node withId(String id) => copyWith(
    id: id,
    children: [
      for (final child in children)
        child.holdsSlot
            ? child.copyWith(id: slotHolderId(id, child.slotVariable!))
            : child,
    ],
  );
}
