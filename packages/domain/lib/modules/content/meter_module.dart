import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';

/// How far a number is between two others, as a bar or a ring.
const meterModule = ModuleType(
  'meter',
  'Meter',
  visual: true,
  size: (2, 1),
  starter: {'value': '{{clock.second}}', 'max': 60},
  styleKeys: ['color'],
  fields: [
    Field('value', 'Value', FieldType.template),
    // Integers only; scale other values with `| times:`.
    Field(
      'min',
      'Min',
      FieldType.number,
      defaultValue: 0,
      min: -1000,
      max: 100000,
    ),
    Field(
      'max',
      'Max',
      FieldType.number,
      defaultValue: 100,
      min: -1000,
      max: 100000,
    ),
    Field(
      'shape',
      'Shape',
      FieldType.choice,
      defaultValue: 'bar',
      choices: {'bar': 'Bar', 'ring': 'Ring'},
    ),
  ],
);
