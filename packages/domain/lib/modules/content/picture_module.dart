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
    Field('source', 'Source (URL or value)', FieldKind.template),
    Field('alt', 'Alt text', FieldKind.template),
    Field('badge', 'Badge', FieldKind.template),
    Field('pad', 'Padding', FieldKind.template),
    Field(
      'fit',
      'Fit',
      FieldKind.choice,
      defaultValue: 'cover',
      choices: {'cover': 'Cover', 'contain': 'Contain'},
    ),
  ],
);
