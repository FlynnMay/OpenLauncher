import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';

const previewModule = ModuleType(
  'preview',
  'Preview',
  visual: true,
  fields: [Field('node', 'Node ID', FieldType.template)],
);
