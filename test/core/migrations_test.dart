import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';

void main() {
  test('the release named in the code is the one in pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(appVersion, version);
    // Plain X.Y.Z: the Android version code is worked out from it.
    expect(appVersion, matches(RegExp(r'^\d+\.\d{1,2}\.\d{1,2}$')));
  });

  test('a config is saved with its format and the release that wrote it', () {
    final written = LauncherConfig().toJson();
    expect((written['v'], written['app']), (saveVersion, appVersion));
    expect(LauncherConfig.fromJson(written).toJson(), written);
  });

  group('a save from a newer release', () {
    final newer = {
      'v': saveVersion + 1,
      'app': '9.0.0',
      'wallpapers': ['/w.png'],
      'layout': {'v': saveVersion + 1, 'layers': <Object?>[]},
    };

    test('is not read, and says which release wrote it', () {
      expect(isNewer(newer), isTrue);
      expect(
        () => migrate(newer),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('9.0.0'), contains(appVersion)),
          ),
        ),
      );
      // Not read in part either.
      expect(() => LauncherConfig.fromJson(newer), throwsFormatException);
      expect(
        () => migrate({'v': saveVersion + 1}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('newer'),
          ),
        ),
      );
    });

    test('nor is its layout sent on its own', () {
      expect(
        () => Layout.fromJson({'v': saveVersion + 1, 'layers': <Object?>[]}),
        throwsFormatException,
      );
    });
  });

  group('a step', () {
    final steps = [
      Migration(
        from: saveVersion,
        to: saveVersion + 1,
        since: '0.2.0',
        rules: [
          Rule(
            'backdrops',
            'Wallpapers are called backdrops',
            (save) => save['backdrops'] = save.remove('wallpapers'),
          ),
        ],
      ),
      Migration(
        from: saveVersion + 1,
        to: saveVersion + 2,
        since: '0.3.0',
        rules: [
          Rule(
            'layoutBy',
            'A layout names who made it',
            (save) => (save['layout']! as Map)['by'] = 'me',
          ),
        ],
      ),
    ];
    final old = {
      'v': saveVersion,
      'wallpapers': ['/w.png'],
      'layout': {'v': saveVersion, 'layers': <Object?>[]},
    };

    test('is run on an older save, in order, and the save restamped', () {
      final next = migrate(old, steps: steps);
      expect(next, {
        'v': saveVersion + 2,
        'backdrops': ['/w.png'],
        'layout': {'v': saveVersion + 2, 'layers': <Object?>[], 'by': 'me'},
      });
      // The save handed in is left as it was.
      expect(old['wallpapers'], ['/w.png']);
    });

    test('is not run on a save already past it', () {
      final later = {...old, 'v': saveVersion + 1, 'layout': null};
      expect(pending(later, steps: steps).map((step) => step.since), ['0.3.0']);
    });

    test('a current save is returned as it is', () {
      expect(migrate(old), same(old));
    });

    test('ends at the current format, each starting where the last ended', () {
      expect(migrations.first.from, 1);
      expect(migrations.last.to, saveVersion);
      for (final (index, step) in migrations.indexed.skip(1)) {
        expect(step.from, migrations[index - 1].to);
      }
    });
  });

  test(
    '3 to 4: the weather place is the System pack\'s, the old prefab goes',
    () {
      Map<String, Object?> weather(String name, String source) => {
        'id': 'system:weather',
        'name': name,
        'root': {
          'id': 'root',
          'modules': {
            'variables': {
              'source': {'value': source, 'type': 'entity'},
            },
          },
        },
      };
      final place = {'name': 'Perth', 'latitude': -31.95, 'longitude': 115.86};
      final next = migrate({
        'v': 3,
        'place': place,
        'prefabs': [
          weather('Weather', 'system:weather'),
          weather('Other', 'system:clock'),
          {'id': 'mine', 'name': 'Mine'},
        ],
        'layout': {'v': 3},
      });
      expect(next.containsKey('place'), isFalse);
      expect(next.containsKey('packSettings'), isFalse);
      expect((next['library']! as Map)['overrides'], {
        'system': {
          'modules': {
            'variables': {
              'location': {'value': place},
            },
          },
        },
      });
      expect(_library(next, 'prefabs').map((prefab) => prefab['name']), [
        'Other',
        'Mine',
      ]);
    },
  );

  test('3 to 4: pack settings are overrides, one already there stays', () {
    final next = applyRule({
      'v': 3,
      'packSettings': {
        'system': {'unit': 'celsius', 'location': 'Perth'},
        'hub': <String, Object?>{},
      },
      'library': {
        'overrides': {
          'system': {
            'name': 'Mine',
            'modules': {
              'variables': {
                'unit': {'value': 'fahrenheit'},
              },
            },
          },
        },
      },
    }, ruleNamed('packSettingsAreVariables')!);
    expect(next, {
      'v': 3,
      'library': {
        'overrides': {
          'system': {
            'name': 'Mine',
            'modules': {
              'variables': {
                'unit': {'value': 'fahrenheit'},
                'location': {'value': 'Perth'},
              },
            },
          },
        },
      },
    });
  });

  test('3 to 4: a feed is a source', () {
    final next = applyRule({
      'v': 3,
      'entities': [
        {'id': 'clock', 'feed': 'launcher://clock'},
        {
          'id': 'web',
          'modules': {
            'feed': {'source': 'states', 'shared': 'ha:states'},
          },
        },
      ],
    }, ruleNamed('feedsAreSources')!);
    final [clock, web] = next['entities']! as List;
    expect(clock, {'id': 'clock', 'source': 'launcher://clock'});
    expect((web as Map)['modules'], {
      'source': {'from': 'states', 'shared': 'ha:states'},
    });
  });

  test('3 to 4: a dock is an overlay', () {
    Map node(String id, Map modules, [Map extra = const {}]) => {
      'id': id,
      ...extra,
      'modules': modules,
    };
    final next = migrate({
      'v': 3,
      'layout': {
        'v': 3,
        'screens': [
          {
            'id': 'home',
            'root': node('home/root', {}, {
              'children': [
                node('games', {
                  'dock': {'position': 'center', 'closeOnPress': true},
                  'overlay': {'dim': 54},
                }),
                node('side', {
                  'dock': {'position': 'left', 'closed': 96},
                }),
                node('plain', {
                  'dock': {'closed': 8},
                }),
                node(
                  'bar',
                  {
                    'dock': {'width': 500},
                  },
                  {'prefab': 'system:quick-actions'},
                ),
              ],
            }),
          },
        ],
      },
      'prefabs': [
        {
          'id': 'drawer',
          'root': node('root', {
            'dock': {'position': 'top'},
            'overlay': {'enabled': false, 'dim': 20},
          }),
          'variants': {
            'side': {
              'overrides': {
                'root': {
                  'modules': {
                    'dock': {'closed': 96},
                  },
                },
              },
            },
          },
        },
      ],
    });
    final screen = _tv(next)['screens'][0] as Map;
    final [games, side, plain, bar] = screen['root']['children'] as List;
    expect(games['modules'], {
      'overlay': {'closeOnPress': true, 'dock': 'middle', 'dim': 54},
    });
    expect(side['modules'], {
      'overlay': {'closed': 96, 'dock': 'left'},
    });
    // Never docked, it stays on its parent's cells.
    expect(plain['modules'], isEmpty);
    // An instance and a variant add to a docked prefab.
    expect(bar['modules'], {
      'overlay': {'width': 500},
    });
    final drawer = _library(next, 'prefabs').single as Map;
    expect(drawer['root']['modules'], {
      'overlay': {'dock': 'top'},
    });
    expect(drawer['variants']['side']['overrides']['root']['modules'], {
      'overlay': {'closed': 96},
    });
  });

  test('3 to 4: a step is {do, node, with}', () {
    final next = migrate({
      'v': 3,
      'entities': [
        {
          'id': 'x',
          'actions': {
            'go': {
              'run': 'os://apps/launch',
              'with': {'package': 'a'},
              'then': {'run': 'launcher://sources/fetch', 'label': 'Fetch'},
            },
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
                    {
                      'run': 'launcher://overlay/open',
                      'with': {'of': 'menu', 'entity': 'card'},
                    },
                  ],
                },
              },
            },
          },
        ],
      },
    });
    final [node] = _library(next, 'nodes');
    expect((node as Map)['modules']['actions'], {
      'go': {
        'do': 'os://apps/launch',
        'with': {'package': 'a'},
        'then': [
          {'do': 'launcher://sources/fetch'},
        ],
      },
    });
    final [home] = _tv(next)['screens']! as List;
    expect((home as Map)['root']['modules']['triggers']['press'], [
      {
        'do': 'dim',
        'node': 'lamp',
        'with': {'value': 40},
      },
      {
        'do': 'launcher://overlay/open',
        'node': 'card',
        'with': {'of': 'menu'},
      },
    ]);
  });

  test('3 to 4: closing a popup is closing an overlay', () {
    final next = migrate({
      'v': 3,
      'entities': [
        {
          'id': 'x',
          'actions': {
            'shut': {'run': 'launcher://popups/close'},
            'open': {
              'run': 'os://apps/launch',
              'with': {'package': 'a'},
            },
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
                    {'run': 'launcher://popups/close'},
                  ],
                },
              },
            },
          },
        ],
      },
    });
    expect(next['v'], saveVersion);
    final [node] = _library(next, 'nodes');
    expect((node as Map)['modules']['actions'], {
      'shut': {'do': 'launcher://overlay/close'},
      'open': {
        'do': 'os://apps/launch',
        'with': {'package': 'a'},
      },
    });
    final [home] = _tv(next)['screens']! as List;
    expect((home as Map)['root']['modules']['triggers']['press'], [
      {'do': 'launcher://overlay/close'},
    ]);
  });
}

/// The TV client's part of a migrated save.
Map _tv(Json save) => (save['clients']! as Map)['tv'] as Map;

/// One list of a migrated save's library.
List _library(Json save, String key) => (save['library']! as Map)[key] as List;
