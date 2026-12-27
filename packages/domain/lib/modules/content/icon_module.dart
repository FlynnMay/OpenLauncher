import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';

const iconModule = ModuleType(
  'icon',
  'Icon',
  visual: true,
  styleKeys: ['color'],
  fields: [
    Field('icon', 'Icon', FieldType.icon),
    Field(
      'size',
      'Size',
      FieldType.number,
      min: 8,
      max: 200,
      step: 2,
      unset: 'Auto',
    ),
  ],
);
