import 'dart:convert';

typedef Schema = Map<String, Object?>;

const schemaBaseUrl =
    'https://raw.githubusercontent.com/FlynnMay/OpenLauncher/main/schemas/';

const commonFile = 'common.schema.json';

Schema common(String name) => {r'$ref': '$commonFile#/\$defs/$name'};

Map<String, Schema> reservedProperties() => {
  r'$schema': {'type': 'string', 'description': 'Where this file is checked.'},
  r'$comment': {'type': 'string', 'description': 'A note for readers.'},
  r'$defs': {
    'type': 'object',
    'description': 'Chunks the objects inside this one can reuse with \$use.',
  },
  r'$use': {
    'type': 'string',
    'description': 'The name of a chunk to put here; keys beside it win.',
  },
};

Schema objectOf(
  Map<String, Schema> properties, {
  List<String> required = const [],
  Object additional = false,
  String? description,
}) => {
  'type': 'object',
  'description': ?description,
  'properties': {...reservedProperties(), ...properties},
  'additionalProperties': additional,
  if (required.isNotEmpty) ...{
    'if': {
      'not': {
        'required': [r'$use'],
      },
    },
    'then': {'required': required},
  },
};

Schema orTemplate(Schema schema) => {
  'anyOf': [schema, common('template'), common('use')],
};

Schema orUse(Schema schema) => {
  'anyOf': [schema, common('use')],
};

Schema mapOf(Schema values, {String? description}) => {
  'type': 'object',
  'description': ?description,
  'additionalProperties': values,
};

Schema listOf(Schema items, {String? description}) => {
  'type': 'array',
  'description': ?description,
  'items': {
    'anyOf': [items, common('spread')],
  },
};

Schema text({String? description, String? pattern}) => {
  'type': 'string',
  'description': ?description,
  'pattern': ?pattern,
};

Schema number({String? description}) => {
  'type': 'number',
  'description': ?description,
};

Schema toggle({String? description}) => {
  'type': 'boolean',
  'description': ?description,
};

Schema oneOfText(Iterable<String> choices, {String? description}) => {
  'enum': choices.toList(),
  'description': ?description,
};

String schemaText(Schema schema) =>
    '${const JsonEncoder.withIndent('  ').convert(schema)}\n';
