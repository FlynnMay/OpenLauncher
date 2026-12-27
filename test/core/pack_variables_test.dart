import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher_domain/fields/field.dart';

import '../support/things.dart';

void main() {
  const library = FieldLibrary({
    'p:host': {'extends': 'text', 'label': 'Server', 'format': 'url'},
    'p:token': {'extends': 'text', 'secret': true},
  });

  Pack packWith(Map<String, Object?> variables) => Pack.fromJson({
    'id': 'p',
    'name': 'P',
    'variables': variables,
  }, library: library)!;

  test('a variable is filled in by the premade field it is typed as', () {
    final pack = packWith({
      'host': {'type': 'host', 'required': true},
    });
    expect(pack.variables['host']!.field, 'p:host');
    final field = pack.variableFields['host']!;
    expect(field.label, 'Server');
    expect(field.required, isTrue);
    expect(field.accepts('https://ha.local'), isTrue);
    expect(field.accepts('ha.local'), isFalse);
  });

  test('a plain type has a plain field, starting at the pack\'s value', () {
    final fields = packWith({
      'title': {'type': 'text', 'value': 'Hi'},
      'size': {'type': 'number', 'value': 1.5},
      'on': {'type': 'bool'},
    }).variableFields;
    expect(fields.values.map((field) => field.type), [
      FieldType.text,
      FieldType.number,
      FieldType.toggle,
    ]);
    expect(fields['title']!.defaultValue, 'Hi');
    expect(fields['size']!.decimal, isTrue);
  });

  test('one that is hidden, conditional or of no known field has none', () {
    final pack = packWith({
      'hidden': {'type': 'text', 'exposed': false, 'value': 'a'},
      'either': {
        'when': '{{x}}',
        'cases': [
          {'equals': 1, 'then': 2},
        ],
      },
      'odd': {'type': 'nothing'},
      'bad key': {'type': 'text'},
    });
    expect(pack.variables.keys, ['hidden', 'either', 'odd']);
    expect(pack.variableFields, isEmpty);
    // It still has the value the pack gave it.
    expect(pack.valuesWith(null), {'hidden': 'a'});
  });

  test('its values are the pack\'s, with the user\'s over them', () {
    final pack = packWith({
      'unit': {'type': 'text', 'value': 'a'},
      'title': {'type': 'text', 'value': 'Hi'},
      'token': {'type': 'token', 'value': 'never'},
    });
    expect(pack.valuesWith(null), {'unit': 'a', 'title': 'Hi'});
    final given = packOverrides({
      'p': {'unit': 'b', 'token': 'never'},
    });
    expect(pack.valuesWith(given['p']), {'unit': 'b', 'title': 'Hi'});
  });

  test('a pack that still says settings is told what to write', () {
    final pack = Pack.fromJson({
      'id': 'p',
      'settings': {
        'host': {'type': 'text'},
      },
    })!;
    expect(
      () => PackContents.parse(pack, const {}),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('"variables"'),
        ),
      ),
    );
  });

  test('a variable typed as a field of a pack not required is refused', () {
    final pack = packWith({
      'home': {'type': 'other:address'},
    });
    expect(() => PackContents.parse(pack, const {}), throwsFormatException);
  });

  group('checking overrides', () {
    final packs = [
      packWith({
        'unit': {'type': 'text'},
        'token': {'type': 'token'},
      }),
    ];
    void check(
      Map<String, Object?> values, {
      Map<String, Object?> saved = const {},
    }) => checkPackOverrides(
      packs,
      packOverrides({'p': values}),
      saved: packOverrides({'p': saved}),
    );

    test('a saved value of a dropped variable does not stop the others', () {
      const saved = {'old': 1, 'unit': 'a'};
      // Sent back as it was, with one value changed.
      check({'old': 1, 'unit': 'b'}, saved: saved);
      // A new value for a variable there is not is still refused.
      expect(
        () => check({'old': 2, 'unit': 'a'}, saved: saved),
        throwsFormatException,
      );
      expect(() => check({'old': 1}), throwsFormatException);
    });

    test('a secret, a value that does not fit or no such pack is refused', () {
      expect(() => check({'token': 'abc'}), throwsFormatException);
      expect(() => check({'unit': 1}), throwsFormatException);
      expect(
        () => checkPackOverrides(
          packs,
          packOverrides({
            'nobody': {'unit': 'a'},
          }),
        ),
        throwsFormatException,
      );
    });

    test('an override of a node of a pack is not a pack\'s', () {
      checkPackOverrides(
        packs,
        packOverrides({
          'p:lamp': {'icon': 'mdi:lamp'},
        }),
      );
    });
  });
}
