import 'dart:convert';

import 'package:openlauncher_domain/save/migration.dart';
import 'package:test/test.dart';

void main() {
  final saves = _saves();

  test('there is a save of every format to run the rules on', () {
    expect(saves.keys.map((name) => name.split(' ').first).toSet(), {
      for (var version = 1; version <= saveVersion; version++) 'v$version',
    });
  });

  // Each rule may be run alone on any save, by hand or out of order.
  for (final step in migrations) {
    for (final rule in step.rules) {
      group('${step.from} to ${step.to}: ${rule.name}, run alone,', () {
        for (final MapEntry(key: name, value: save) in saves.entries) {
          test('reads a $name save, and a second run changes nothing', () {
            final once = applyRule(save, rule);
            final twice = applyRule(once, rule);
            expect(jsonEncode(twice), jsonEncode(once));
          });
        }
      });
    }
  }

  test('a rule run alone leaves the save it is given as it was', () {
    final save = saves['v2']!;
    final before = jsonEncode(save);
    for (final step in migrations) {
      for (final rule in step.rules) {
        applyRule(save, rule);
      }
    }
    expect(jsonEncode(save), before);
  });
}

/// A save of every format, by name: each written one, and each brought up
/// to every later format.
Map<String, Json> _saves() {
  final written = {'v1': _v1, 'v2': _v2, 'v3': _v3, 'v4': _v4};
  return {
    for (final MapEntry(key: name, value: save) in written.entries) ...{
      name: _mutable(save),
      for (final step in pending(save))
        'v${step.to} (from $name)': migrate(
          _mutable(save),
          steps: [...pending(save).where((earlier) => earlier.to <= step.to)],
        ),
    },
  };
}

/// As a save read from a file is: every map and list can be changed.
Json _mutable(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Json;

Map<String, Object?> _button(String id, List<Object?> press) => {
  'id': id,
  'kind': 'button',
  'on': {'press': press},
};

/// What 0.1.0 wrote.
const _v1 = <String, Object?>{
  'v': 1,
  'entities': [
    {
      'id': 'mine',
      'actions': {
        'forceStop': {'run': 'launchApp'},
        'kill': {'run': 'forceStopApp'},
      },
    },
  ],
  'layout': {
    'v': 1,
    'layers': [
      {
        'id': 'home',
        'root': {
          'id': 'root',
          'kind': 'pane',
          'children': [
            {
              'id': 'stop',
              'kind': 'button',
              'on': {
                'press': [
                  {'do': 'forceStop', 'entity': '{{source.id}}'},
                  {'do': 'setup', 'entity': 'system'},
                ],
              },
            },
            {'id': 'card', 'prefab': 'app-card'},
          ],
        },
      },
    ],
  },
  'prefabs': [
    {
      'id': 'p',
      'name': 'P',
      'root': {'id': 'p', 'kind': 'pane'},
    },
  ],
};

/// What 0.1.1 wrote.
final _v2 = <String, Object?>{
  'v': 2,
  'place': {'name': 'Sydney', 'lat': -33.9, 'lon': 151.2},
  'entities': [
    {
      'id': 'mine',
      'actions': {
        'go': {
          'run': 'launchApp',
          'with': {'package': 'a'},
        },
        'dim': {'run': 'setVariable'},
      },
      'feed': {'from': 'http', 'url': 'http://ha/x', 'every': 30},
    },
    {
      'id': 'now',
      'feed': {'from': 'clock'},
    },
  ],
  'layout': {
    'v': 2,
    'layers': [
      {
        'id': 'home',
        'blur': 3,
        'root': {
          'id': 'root',
          'kind': 'pane',
          'on': {
            'reveal': [
              {'do': 'newLayer', 'entity': 'layers', 'dim': 0.5},
            ],
          },
          'children': [
            _button('open', [
              {'do': 'open', 'entity': '{{source.id}}'},
              {'do': 'set', 'entity': 'variables', 'var': 'open'},
            ]),
            {
              'id': 'games',
              'kind': 'pane',
              'hidden': true,
              'options': {'dock': 'center', 'width': 500},
              'children': [
                {'id': 'clock', 'kind': 'clock', 'w': 2, 'h': 1},
              ],
            },
            {
              'id': 'left',
              'kind': 'pane',
              'options': {'dock': 'left', 'closed': 96},
            },
            {
              'id': 'near',
              'kind': 'pane',
              'options': {'dock': 'inline'},
            },
            {
              'id': 'quick-actions',
              'kind': 'pane',
              'options': {'dock': 'center', 'rowHeight': 40},
            },
          ],
        },
      },
      {
        'id': 'top',
        'dim': 0.25,
        'modal': true,
        'root': {'id': 'top/root', 'kind': 'pane'},
      },
    ],
  },
  'prefabs': [
    {
      'id': 'menu',
      'name': 'Menu',
      'root': {
        'id': 'root',
        'kind': 'pane',
        'options': {'dock': 'center'},
      },
    },
  ],
};

/// What 0.2.0 wrote.
const _v3 = <String, Object?>{
  'v': 3,
  'place': {'name': 'Sydney'},
  'packSettings': {
    'system': {'unit': 'celsius'},
  },
  'entities': [
    {'id': 'clock', 'feed': 'launcher://clock'},
    {
      'id': 'x',
      'actions': {
        'go': {
          'run': 'os://apps/launch',
          'with': {'package': 'a'},
          'then': {'run': 'launcher://sources/fetch'},
        },
      },
      'modules': {
        'feed': {'source': 'states', 'shared': 'ha:states'},
      },
    },
  ],
  'layout': {
    'v': 3,
    'screens': [
      {
        'id': 'home',
        'root': {
          'id': 'home/root',
          'modules': {
            'triggers': {
              'press': [
                {'do': 'dim', 'entity': 'lamp', 'value': 40},
                {'run': 'launcher://popups/close'},
              ],
            },
          },
          'children': [
            {
              'id': 'games',
              'modules': {
                'dock': {'position': 'center', 'closeOnPress': true},
                'overlay': {'dim': 54},
              },
            },
            {
              'id': 'side',
              'prefab': 'system:sidebar',
              'modules': {
                'dock': {'closed': 96},
              },
            },
          ],
        },
      },
    ],
  },
  'prefabs': [
    {
      'id': 'system:weather',
      'root': {
        'id': 'root',
        'modules': {
          'variables': {
            'source': {'value': 'system:weather', 'type': 'entity'},
          },
        },
      },
    },
  ],
};

/// What this release writes.
const _v4 = <String, Object?>{
  'v': 4,
  'library': {
    'overrides': {
      'system': {
        'modules': {
          'variables': {
            'location': {'value': 'Sydney'},
          },
        },
      },
    },
    'nodes': [
      {
        'id': 'x',
        'name': 'X',
        'category': 'value',
        'modules': {
          'source': {'from': 'launcher://clock'},
          'actions': {
            'go': {
              'do': 'os://apps/launch',
              'with': {'package': 'a'},
              'then': [
                {'do': 'launcher://sources/fetch'},
              ],
            },
          },
        },
      },
    ],
    'prefabs': <Object?>[],
  },
  'clients': {
    'tv': {
      'name': 'TV',
      'inbox': 'home/root',
      'screens': [
        {
          'id': 'home',
          'root': {
            'id': 'home/root',
            'modules': {
              'triggers': {
                'press': [
                  {'do': 'go', 'node': 'x'},
                  {'do': 'launcher://overlay/close'},
                ],
              },
            },
            'children': [
              {
                'id': 'games',
                'modules': {
                  'overlay': {'dock': 'middle', 'dim': 54},
                  'source': {'from': 'states'},
                },
              },
            ],
          },
        },
      ],
    },
  },
};
