import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/save/migration.dart';
import 'package:test/test.dart';

void main() {
  const app = {
    'id': 'system:app/com.example.tv',
    'category': 'app',
    'label': 'Example',
    'name': 'Example TV',
    'placed': true,
    'data': {
      'package': 'com.example.tv',
      'shape': 'banner',
      'nested': {'a': 1},
    },
    'actions': {
      'open': {
        'do': 'os://apps/launch',
        'with': {'package': '{{self.package}}'},
        'label': 'Open',
        'access': 'protected',
      },
    },
  };

  List<Node> nodesOf(List<Object?> entities) {
    final next = migrate({'v': 3, 'entities': entities});
    final library = next['library']! as Map;
    return [
      for (final json in library['nodes']! as List) Node.fromJson(json as Map),
    ];
  }

  group('an entity of a 0.2.0 save', () {
    test('is a node of the library: its label, category and inbox', () {
      final [node] = nodesOf([app]);
      expect(node.id, 'system:app/com.example.tv');
      expect(node.name, 'Example');
      expect(node.category, 'app');
      expect(node.inbox, isTrue);
      expect(node.isInstance, isFalse);
    });

    test('has its data as public variables and the device name as one', () {
      final [node] = nodesOf([app]);
      expect(node.vars['package']!.value, 'com.example.tv');
      expect(node.vars['package']!.access, NodeAccess.public);
      expect(node.vars['nested']!.value, {'a': 1});
      expect(node.deviceName, 'Example TV');
    });

    test('has a device name that is its label unless said', () {
      final [node] = nodesOf([
        {'id': 'x', 'label': 'Lamp'},
      ]);
      expect((node.name, node.deviceName), ('Lamp', 'Lamp'));
    });

    test('has actions and a fetch as modules', () {
      final [node] = nodesOf([
        {...app, 'source': 'launcher://clock'},
      ]);
      expect(node.actions['open']!.operation, 'os://apps/launch');
      expect(node.actions['open']!.access, NodeAccess.protected);
      expect(node.source!.name, 'launcher://clock');
    });

    test('has a fetch written in place', () {
      final [node] = nodesOf([
        {
          'id': 'x',
          'source': {'url': 'https://x.test', 'every': 60},
        },
      ]);
      expect(node.source!.inline, {'url': 'https://x.test', 'every': 60});
    });

    test('is named by its id and is a value when it says neither', () {
      final [node] = nodesOf([
        {'id': 'x', 'label': ''},
      ]);
      expect((node.name, node.category), ('x', userCategory));
    });

    test('is left out without an id', () {
      expect(
        nodesOf([
          {'label': 'x'},
          'x',
        ]),
        isEmpty,
      );
    });
  });

  test('a 0.2.0 save\'s screens are the TV client\'s, its prefabs the '
      'library\'s', () {
    final next = migrate({
      'v': 3,
      'layout': {
        'v': 3,
        'inbox': 'home/root',
        'screens': [
          {'id': 'home'},
        ],
      },
      'prefabs': [
        {
          'id': 'mine',
          'root': {'id': 'mine'},
        },
      ],
      'wallpapers': ['/w.png'],
    });
    expect(next['clients'], {
      'tv': {
        'name': 'TV',
        'inbox': 'home/root',
        'screens': [
          {'id': 'home'},
        ],
        'overrides': {
          'launcher': {
            'modules': {
              'variables': {
                'wallpapers': {
                  'value': ['/w.png'],
                },
              },
            },
          },
        },
      },
    });
    expect((next['library']! as Map)['prefabs'], [
      {
        'id': 'mine',
        'root': {'id': 'mine'},
      },
    ]);
    expect(next.containsKey('layout'), isFalse);
    expect(next.containsKey('wallpapers'), isFalse);
  });

  group('names and pictures of a 0.2.0 save', () {
    const path = '/data/user/0/app/files/custom-icons';
    Map<String, Object?> saved() => {
      'v': 3,
      'entities': [
        {'id': 'mine', 'label': 'Mine'},
      ],
      'layout': {
        'v': 3,
        'screens': [
          {
            'id': 'home',
            'root': {
              'id': 'home/root',
              'children': [
                {'id': 'games'},
              ],
            },
          },
        ],
      },
      'names': {'system:app/a': 'Films', 'mine': 'Morning'},
      'iconOverrides': {
        'system:app/a': '$path/1.png',
        'mine': '$path/2.png',
        'node:games': '$path/3.png',
        'node:gone': '$path/4.png',
      },
      'iconSources': {'system:input/hdmi1': 'system:app/com.ps'},
    };

    Map<String, Object?> variables(Object? node) =>
        ((node! as Map)['modules']! as Map)['variables']!
            as Map<String, Object?>;

    test('are overrides on pack nodes', () {
      final next = migrate(saved());
      expect((next['library']! as Map)['overrides'], {
        'system:app/a': {
          'name': 'Films',
          'modules': {
            'variables': {
              'icon': {'value': 'host://files/1.png'},
              'shape': {'value': 'banner'},
            },
          },
        },
        'system:input/hdmi1': {
          'modules': {
            'variables': {
              'icon': {'value': "{{system:'app/com.ps'.icon}}"},
              'shape': {'value': "{{system:'app/com.ps'.shape}}"},
            },
          },
        },
      });
      for (final key in ['names', 'iconOverrides', 'iconSources']) {
        expect(next.containsKey(key), isFalse);
      }
    });

    test('are set on the user\'s own nodes and on nodes on a screen', () {
      final next = migrate(saved());
      final [mine] = (next['library']! as Map)['nodes']! as List;
      expect((mine as Map)['name'], 'Morning');
      expect(variables(mine), {
        'icon': {'value': 'host://files/2.png', 'access': 'public'},
        'shape': {'value': 'banner', 'access': 'public'},
      });
      final screens = ((next['clients']! as Map)['tv']! as Map)['screens'];
      final root = ((screens! as List).single as Map)['root']! as Map;
      expect(variables((root['children']! as List).single), {
        'icon': {'value': 'host://files/3.png'},
      });
      expect(next.toString(), isNot(contains('4.png')));
    });

    test('move the same when the rule runs before the library exists', () {
      var save = applyRule(saved(), ruleNamed('overridesInTheLibrary')!);
      save = applyRule(save, ruleNamed('oneLibraryAndClients')!);
      final [mine] = (save['library']! as Map)['nodes']! as List;
      expect((mine as Map)['name'], 'Morning');
      expect(variables(mine)['icon'], {
        'value': 'host://files/2.png',
        'access': 'public',
      });
      expect(((save['library']! as Map)['overrides']! as Map).keys, [
        'system:app/a',
        'system:input/hdmi1',
      ]);
    });
  });

  group('a node', () {
    test('saves its category and inbox only when set', () {
      expect(Node.fromJson({'id': 'a'}).toJson(), {'id': 'a'});
      final json = {'id': 'a', 'category': 'app', 'inbox': true};
      expect(Node.fromJson(json).toJson(), json);
    });

    test('keeps them when copied', () {
      final node = Node.fromJson({'id': 'a', 'category': 'c', 'inbox': true});
      final copy = node.copyWith(name: 'n').withVariant('v');
      expect((copy.category, copy.inbox), ('c', true));
    });

    test('is not offered fetch or actions as modules to add', () {
      for (final name in ['source', 'actions']) {
        expect(moduleNamed(name)!.use, ModuleUse.generated);
      }
    });
  });

  test('entity variables and the old device addresses are rewritten', () {
    final next = migrate({
      'v': 3,
      'layout': {
        'v': 3,
        'screens': [
          {
            'id': 'home',
            'root': {
              'id': 'card',
              'modules': {
                'variables': {
                  'source': {'type': 'entity', 'value': 'system:app/a'},
                },
                'triggers': {
                  'press': [
                    {
                      'run': 'os://access/change',
                      'with': {'access': 'homeButton'},
                    },
                    {'run': 'os://settings/open'},
                  ],
                },
              },
            },
          },
        ],
      },
    });
    final tv = (next['clients']! as Map)['tv'] as Map;
    final modules = ((tv['screens'] as List).single as Map)['root']['modules'];
    expect(modules['variables']['source']['type'], 'node');
    expect(modules['triggers']['press'], [
      {
        'do': 'os://device/access',
        'with': {'access': 'homeButton'},
      },
      {'do': 'os://device/settings'},
    ]);
  });
}
