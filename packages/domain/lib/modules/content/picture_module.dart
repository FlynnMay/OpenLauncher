import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';

/// A picture from a web address, a file or a value.
const pictureModule = ModuleType(
  'picture',
  'Picture',
  visual: true,
  size: (2, 2),
  styleKeys: ['radius'],
  fields: [
    Field('source', 'Source (URL or value)', FieldType.template),
    Field('alt', 'Alt text', FieldType.template),
    Field('badge', 'Badge', FieldType.template),
    Field('pad', 'Padding', FieldType.template),
    Field(
      'fit',
      'Fit',
      FieldType.choice,
      defaultValue: 'cover',
      choices: {'cover': 'Cover', 'contain': 'Contain'},
    ),
  ],
);
