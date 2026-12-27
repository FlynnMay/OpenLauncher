import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/sources/sources.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/clock/tick.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/kernel/sources/source_rows.dart';
import 'package:openlauncher_engine/view/widgets/picture.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';

const _lamp =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
    '<circle cx="5" cy="5" r="4"/></svg>';

const _apps = {
  'from': 'apps',
  'where': "{{row.package != 'skip.me'}}",
  'node': {
    'id': 'app/{{row.package}}',
    'category': 'app',
    'name': '{{row.label}}',
    'inbox': true,
    'modules': {
      'variables': {
        'package': {'value': '{{row.package}}', 'access': 'public'},
        'icon': {'value': '{{row.icon}}', 'access': 'public'},
        'shape': {
          'value': "{{row.banner ? 'banner' : 'icon'}}",
          'access': 'public',
        },
      },
      'actions': {
        'open': {
          'do': 'os://apps/launch',
          'with': {'package': '{{row.package}}', 'from': '{{self.id}}'},
        },
      },
    },
  },
};

Uint8List _pack(
  String id,
  Map<String, Object> files, {
  List<String> requires = const [],
}) => zipOf({
  'pack.json': jsonEncode({'id': id, 'requires': requires}),
  for (final MapEntry(key: path, value: content) in files.entries)
    path: content is String ? content : jsonEncode(content),
});

Future<PackRefused> _refusedDelete(PackStore store, String id) async {
  try {
    await store.delete(id);
  } on PackRefused catch (refusal) {
    return refusal;
  }
  fail('Not refused');
}

void main() {
  group('a template', () {
    Object? row(String root) => root == 'row' ? {'n': 2, 'a': 'x'} : null;

    test('fills only what reads the roots it is given', () {
      expect(Template.parse('{{row.n}}').fill({'row'}, row), 2);
      expect(
        Template.parse('{{row.a}} and {{self.id | upper}}').fill({'row'}, row),
        'x and {{self.id | upper}}',
      );
      expect(
        Template.parse("{{self.on ? 'a' : 'b'}}").fill({'row'}, row),
        "{{self.on ? 'a' : 'b'}}",
      );
      expect(Template.parse('{{row.none}}').fill({'row'}, row), isNull);
    });

    test('finds a part of a value', () {
      String said(String template) =>
          Template.parse(template).render((_) => 'HDMI 12');
      expect(said(r'{{x | match:(\d+)\s*$}}'), '12');
      expect(said('{{x | match:HD}}'), 'HD');
      expect(said('{{x | match:nothing}}'), '');
      expect(said('{{x | match:(}}'), '');
    });
  });

  group('the System pack', () {
    late FakeDevice platform;

    ProviderContainer container() {
      platform = FakeDevice(
        [
          InstalledApp(
            packageName: 'a.b',
            label: 'AB',
            iconPath: '/a.png',
            isBanner: true,
          ),
          InstalledApp(
            packageName: 'c.d',
            label: 'CD',
            iconPath: '/c.png',
            isBanner: false,
          ),
          InstalledApp(packageName: 'e.f', label: 'EF', isBanner: false),
        ],
        [
          TvInput(id: 'hw2', label: 'HDMI 2', type: TvInputType.hdmi),
          TvInput(id: 'tuner', label: 'TV', type: TvInputType.tuner),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('makes the apps, as the launcher always has', () async {
      final nodes = await container().read(nodesProvider.future);
      final app = nodes.byId(appId('a.b'))!;
      expect(app.category, appCategory);
      expect(app.name, 'AB');
      expect(app.inbox, isTrue);
      expect(app.data, {
        'package': 'a.b',
        NodePicture.icon: '/a.png',
        NodePicture.shape: NodePicture.banner,
      });
      expect(app.actions.keys, ['open', 'info', 'uninstall']);
      expect(
        app.actions['open'],
        isA<Action>()
            .having(
              (action) => action.operation,
              'operation',
              'os://apps/launch',
            )
            .having((action) => action.bound, 'bound', {
              'package': '{{self.package}}',
            }),
      );
      expect(nodes.byId(appId('c.d'))!.data[NodePicture.shape], 'icon');
      expect(
        nodes.byId(appId('e.f'))!.data.containsKey(NodePicture.icon),
        isFalse,
      );
    });

    test('makes the inputs, numbered, with a picture of each type', () async {
      final c = container();
      final nodes = await c.read(nodesProvider.future);
      final hdmi = nodes.byId(inputId('hw2'))!;
      expect(hdmi.category, inputCategory);
      expect(hdmi.data['input'], 'hw2');
      expect(hdmi.data['number'], '2');
      expect(hdmi.data[NodePicture.shape], NodePicture.lineArt);
      expect(
        File(hdmi.data[NodePicture.icon]! as String).readAsStringSync(),
        File('packs/system/images/input-hdmi.svg').readAsStringSync(),
      );
      final tuner = nodes.byId(inputId('tuner'))!;
      expect(tuner.data.containsKey('number'), isFalse);
      expect(tuner.data[NodePicture.icon], endsWith('input-tuner.svg'));

      await c
          .read(actionRunnerProvider)
          .run(Step('open', node: inputId('hw2')));
      expect(platform.launched, ['hw2']);
    });

    test('starts the home screen, the quick actions on it', () async {
      final c = container();
      final pack = (await c.read(packsProvider.future)).starting!;
      final (id, start) = (pack.start, pack.starting!);
      expect(id, 'system:home');
      expect(start.inbox, 'main');
      final menu = start.start.root.children.last;
      expect((menu.id, menu.prefab), ('quick-actions', 'system:quick-actions'));

      await c.read(packsProvider.future);
      final menuNode = withOverlayInstances(
        start,
        c.read(prefabsProvider),
      ).container('quick-actions')!;
      expect((menuNode.dock, menuNode.hiddenWhenClosed), ('middle', true));
      final list = menuNode.children.last;
      expect(list.children.map((button) => button.vars['label']?.value), [
        'Open',
        'App info',
        'Uninstall',
        'Remove',
      ]);
      expect(list.children.first.id, 'quick-actions/open');
      expect(menuNode.vars.keys, ['source']);
    });

    test('has a folder, a section and a sidebar that hold what is put in '
        'them', () {
      expect(
        [
          for (final prefab in systemPrefabs)
            if (prefab.slots.isNotEmpty)
              (prefab.id, prefab.card, prefab.slots.join()),
        ],
        [
          ('system:folder', 'system:folder-card', 'content'),
          ('system:section', null, 'content'),
          ('system:sidebar', null, 'content'),
        ],
      );
      final sidebar = systemPrefab(sidebarId);
      expect(sidebar.rootAs('side').prefabRules.keys, [
        'system:app-card',
        'system:folder-card',
      ]);
      expect(Prefab.fromJson(sidebar.toJson())!.toJson(), sidebar.toJson());
    });

    test('has a picture for every type of input', () {
      for (final type in TvInputType.values) {
        expect(
          File('packs/system/images/input-${type.name}.svg').existsSync(),
          isTrue,
          reason: type.name,
        );
      }
    });
  });

  test('a badge widens for its text, which is never markup', () {
    expect(badgeSvg('2'), contains('width="26.0"'));
    expect(badgeSvg('12'), contains('width="36.0"'));
    expect(badgeSvg('<b>'), contains('&lt;b&gt;</text>'));
  });

  group('a source', () {
    test('is http(s) or os, polled or watched', () {
      final apps = Source.fromJson({'url': 'os://apps', 'watch': true})!;
      expect(apps.answeredHere, isTrue);
      expect(apps.watch, isTrue);
      expect(apps.every, isNull);
      expect(
        Source.fromJson({'url': 'https://x.test/a', 'every': 1})!.every,
        WebFetch.minEvery,
      );
      for (final not in ['file:///etc', 'os://', 'x.test', 4]) {
        expect(Source.fromJson({'url': not}), isNull);
      }
      expect(Source.fromJson(apps.toJson()), apps);
    });

    test('finds its rows in the answer', () {
      final source = Source('os://x', rows: 'result.items');
      expect(
        source.rowsOf({
          'result': {
            'items': [1, 2],
          },
        }),
        [1, 2],
      );
      expect(source.rowsOf({'result': {}}), isEmpty);
      expect(Source('os://x').rowsOf({'one': 1}), [
        {'one': 1},
      ]);
    });
  });

  group('a node source', () {
    test('an action\'s follow ups are a list of steps', () {
      const next = Step('launcher://sources/fetch', args: {'source': 'states'});
      final action = Action.fromJson({
        'do': 'https://x.test/a',
        'then': [next.toJson(), next.toJson()],
      })!;
      expect(action.then, [next, next]);
      expect(Action.fromJson(action.toJson()), action);
      expect(Action.fromJson({'do': 'https://x.test/a'})!.then, isEmpty);
    });

    test('is only a pack\'s own when the launcher says so', () {
      final claiming = NodeSource.fromJson({
        'url': 'https://x.test/a',
        'pack': 'ha',
        'auth': 'ha',
      })!;
      expect(claiming.resolved!.pack, isNull);
      final named = NodeSource(
        'states',
        inline: const {'url': 'https://x.test/a'},
        shared: 'ha:states',
      );
      expect(named.resolved!.pack, 'ha');
    });

    test('is an address, a source of its pack by name, or one in place', () {
      final address = NodeSource.fromJson('launcher://clock')!;
      expect(address.isAddress, isTrue);
      expect(address.at('clock'), (
        id: 'launcher://clock',
        source: Source('launcher://clock', watch: true),
      ));
      final named = NodeSource.fromJson('states')!;
      expect((named.isAddress, named.at('lounge')), (false, null));
      final inline = NodeSource.fromJson({
        'url': 'https://x.test/a',
        'every': 30,
      })!;
      expect(inline.at('lounge')?.id, 'lounge');
      expect(inline.at('lounge')?.source.every, 30);
      final typing = NodeSource.fromJson({'url': 'https://'})!;
      expect(typing.resolved, isNull);
      expect(typing.toJson(), {'url': 'https://'});
      for (final source in [address, named, inline]) {
        expect(NodeSource.fromJson(source.toJson()), source);
      }
      expect(NodeSource.fromJson(''), isNull);
      expect(NodeSource.fromJson(4), isNull);
    });

    test("the launcher's own answer at their addresses", () async {
      final c = ProviderContainer(
        overrides: [
          ...localHost(packsOnDisk: true),
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          nowProvider.overrideWithValue(() => DateTime(2026, 10, 11, 15, 4)),
        ],
      );
      addTearDown(c.dispose);
      final at = NodeSource('launcher://clock').at('clock')!;
      final held = c.listen(sourceValueProvider(at), (_, _) {});
      addTearDown(held.close);
      expect(
        await c.read(sourceValueProvider(at).future),
        containsPair('time', '15:04'),
      );
      expect(
        () => c.read(
          sourceValueProvider(NodeSource('launcher://nothing').at('x')!).future,
        ),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });

  group('a generator', () {
    final generator = Generator.fromJson(_apps)!;

    test('reads the pack\'s settings, so a user can prefix its names', () {
      final prefixed = Generator.fromJson({
        'from': 'rows',
        'node': {
          'id': '{{settings.prefix}}/{{row.id}}',
          'name': '{{settings.prefix}} {{row.name}}',
        },
      })!;
      final made = prefixed.nodesFrom(
        [
          {'id': 'a', 'name': 'Lamp'},
        ],
        settings: {'prefix': 'Lounge'},
      );
      expect((made.single.id, made.single.name), ('Lounge/a', 'Lounge Lamp'));
    });

    test('makes a node of each row it holds for', () {
      final made = generator.nodesFrom([
        {'package': 'a.b', 'label': 'AB', 'icon': '/a.png', 'banner': true},
        {'package': 'c.d', 'label': 'CD', 'banner': false},
        {'package': 'skip.me', 'label': 'Skip'},
        {'package': 'a.b', 'label': 'Again'},
      ]);
      expect(made.map((node) => node.id), ['app/a.b', 'app/c.d']);
      final ab = made.first;
      expect(ab.name, 'AB');
      expect(ab.inbox, isTrue);
      expect(ab.data, {'package': 'a.b', 'icon': '/a.png', 'shape': 'banner'});
      expect(made.last.data.containsKey('icon'), isFalse);
      expect(ab.actions['open']!.bound, {
        'package': 'a.b',
        'from': '{{self.id}}',
      });
    });

    test('makes no more than its limit', () {
      final made = generator.nodesFrom([
        for (var i = 0; i < Generator.maxNodes + 5; i++) {'package': '$i'},
      ]);
      expect(made, hasLength(Generator.maxNodes));
    });
  });

  group('packs with entities', () {
    late Directory tmp;
    late FakeDevice platform;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('openlauncher_sources');
      addTearDown(() => tmp.delete(recursive: true));
      platform = FakeDevice(
        [
          InstalledApp(
            packageName: 'a.b',
            label: 'AB',
            iconPath: '/a.png',
            isBanner: true,
          ),
          InstalledApp(packageName: 'skip.me', label: 'Skip', isBanner: false),
        ],
        [TvInput(id: 'hw1', label: 'HDMI 1', type: TvInputType.hdmi)],
      );
    });

    ProviderContainer container(Map<String, Uint8List> bundled) {
      final container = ProviderContainer(
        overrides: [
          ...localHost(packsOnDisk: true),
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
          packsDirProvider.overrideWith(
            (ref) => Directory('${tmp.path}/packs'),
          ),
          bundledPacksProvider.overrideWithValue(BundledPacks(bundled)),
        ],
      );
      addTearDown(() => closePacks(container));
      return container;
    }

    Future<PackRefused> refused(PackStore store, Uint8List zip) async {
      try {
        await store.install(Stream.value(zip));
      } on PackRefused catch (refusal) {
        return refusal;
      }
      fail('Not refused');
    }

    final system = _pack('sys', {
      'apps/source.json': {'url': 'os://apps', 'watch': true},
      'inputs/source.json': {'url': 'os://inputs'},
      'apps/generator.json': _apps,
      'inputs/generator.json': {
        'from': 'inputs',
        'node': {
          'id': 'socket/{{row.id}}',
          'name': '{{row.label}}',
          'modules': {
            'variables': {
              'type': {'value': '{{row.type}}', 'access': 'public'},
              'icon': {'value': 'pack:sys/images/lamp.svg', 'access': 'public'},
            },
          },
        },
      },
      'lamp/node.json': {
        'id': 'lamp',
        'name': 'Lamp',
        'modules': {
          'variables': {
            'icon': {'value': 'pack:sys/images/none.svg', 'access': 'public'},
          },
        },
      },
      'images/lamp.svg': _lamp,
      'tile/prefab.json': {
        'id': 'tile',
        'name': 'Tile',
        'root': {'id': 'tile'},
      },
    });

    test('a built-in pack makes entities from the device', () async {
      final c = container({'sys': system});
      final nodes = await c.read(nodesProvider.future);
      final app = nodes.byId('sys:app/a.b')!;
      expect(app.data, {'package': 'a.b', 'icon': '/a.png', 'shape': 'banner'});
      expect(app.actions['open']!.operation, 'os://apps/launch');
      expect(nodes.byId('sys:app/skip.me'), isNull);

      final input = nodes.byId('sys:socket/hw1')!;
      expect(input.data['type'], 'hdmi');
      expect(File(input.data['icon']! as String).readAsStringSync(), _lamp);
      expect(nodes.byId('sys:lamp')!.data.containsKey('icon'), isFalse);

      expect(c.read(prefabsProvider)['sys:tile']?.name, 'Tile');
    });

    test('a watched source is read again when the device says', () async {
      final c = container({'sys': system});
      final held = c.listen(nodesProvider, (_, _) {});
      addTearDown(held.close);
      expect((await c.read(nodesProvider.future)).byId('sys:app/c.d'), isNull);

      platform.apps = [
        ...platform.apps,
        InstalledApp(packageName: 'c.d', label: 'CD', isBanner: false),
      ];
      platform.notifyAppsChanged();
      await pumpEventQueue();
      expect(
        (await c.read(nodesProvider.future)).byId('sys:app/c.d'),
        isNotNull,
      );
    });

    test('a node is fed by a source of its pack, sharing it', () async {
      final c = container(const {});
      final store = c.read(packStoreProvider);
      expect(
        (await refused(
          store,
          _pack('ha', {
            'x/node.json': {
              'id': 'x',
              'modules': {
                'source': {'from': 'nowhere'},
              },
            },
          }),
        )).message,
        contains('not a source'),
      );
      await store.install(
        Stream.value(
          _pack('ha', {
            'time/source.json': {'url': 'launcher://clock'},
            'lounge/node.json': {
              'id': 'lounge',
              'modules': {
                'source': {'from': 'time'},
              },
            },
          }),
        ),
      );
      final lounge = (await c.read(nodesProvider.future)).byId('ha:lounge')!;
      expect(lounge.source?.at(lounge.id)?.id, 'ha:time');
      final held = c.listen(
        valueProvider((root: 'ha:lounge', reader: null)),
        (_, _) {},
      );
      addTearDown(held.close);
      await pumpEventQueue();
      expect(held.read(), containsPair('time', isA<String>()));
      expect(lounge.source?.name, 'time');
    });

    test('a pack file may be JSONC, a .json one may not', () async {
      final c = container(const {});
      final store = c.read(packStoreProvider);
      await store.install(
        Stream.value(
          _pack('ha', {
            'x/node.jsonc': '{ "id": "x", // a comment\n "name": "X", }',
          }),
        ),
      );
      expect((await store.list()).any((pack) => pack.id == 'ha'), isTrue);
      expect(
        (await refused(
          store,
          _pack('hb', {
            'x/node.json': '{ "id": "x", // a comment\n "name": "X" }',
          }),
        )).message,
        startsWith('x/node.json:1:'),
      );
    });

    test('a source variable is typed and read as its own name', () async {
      final c = container(const {});
      final store = c.read(packStoreProvider);
      await store.install(
        Stream.value(
          _pack('ha', {
            'place/node.json': {'id': 'place'},
            'x/field/place.json': {'extends': 'text'},
            'x/source.json': {
              'url': 'https://x.test/{{place}}',
              'variables': {
                'place': {'type': 'place', 'value': 'A', 'required': true},
              },
            },
            'x/generator.json': {
              'from': 'x',
              'node': {'id': 'made', 'name': '{{place}}'},
            },
          }),
        ),
      );
      final contents = (await c.read(packsProvider.future)).all
          .singleWhere((one) => one.id == 'ha');
      final place = contents.sources['x']!.variables['place']!;
      expect((place.field, place.required), ('ha:place', true));
      expect(contents.generators['x']!.node['name'], '{{place}}');
    });

    test('a source variable cannot take a name the launcher reads', () async {
      final store = container(const {}).read(packStoreProvider);
      expect(
        (await refused(
          store,
          _pack('ha', {
            'x/source.json': {
              'url': 'https://x.test/a',
              'variables': {
                'settings': {'value': 1},
              },
            },
          }),
        )).message,
        contains('a name the launcher reads itself'),
      );
    });

    test('a pack\'s defs.jsonc is chunks every file in it can use', () async {
      final c = container(const {});
      final store = c.read(packStoreProvider);
      await store.install(
        Stream.value(
          _pack('ha', {
            'defs.jsonc': '{ "\$defs": { "light": { "name": "Lamp" } } }',
            'x/node.jsonc': '{ "id": "x", "\$use": "light" }',
          }),
        ),
      );
      final contents = (await c.read(packsProvider.future)).all;
      final node = contents.singleWhere((one) => one.id == 'ha').nodes.single;
      expect(node.id, 'ha:x');
      expect(node.deviceName, 'Lamp');
      expect(
        (await refused(
          store,
          _pack('hb', {'x/node.json': '{ "id": "x", "\$use": "missing" }'}),
        )).message,
        contains('"missing" is not defined'),
      );
    });

    test('a pack writes short names, given its own id as it loads', () async {
      final c = container(const {});
      final store = c.read(packStoreProvider);
      Future<String> why(Map<String, Object> files) async =>
          (await refused(store, _pack('ha', files))).message;

      expect(
        await why({
          'x/node.json': {'id': 'other:x'},
        }),
        contains('must be letters, digits, "_" and "-"'),
      );
      expect(
        await why({
          'states/source.json': {'url': 'os://apps'},
          'x/generator.json': {
            'from': 'states',
            'node': {'id': 'other:{{row.id}}'},
          },
        }),
        contains('must be a name without ":"'),
      );
      expect(
        await why({
          'x/generator.json': {
            'from': 'states',
            'node': {'id': '{{row.id}}'},
          },
        }),
        contains('not a source'),
      );
      expect(
        await why({
          'x/source.json': {'url': 'ftp://x'},
        }),
        contains('"url"'),
      );
      expect(await why({'x/node.json': '{'}), startsWith('x/node.json:1:'));
      expect(
        await why({
          'x/entity.json': {'id': 'x'},
        }),
        contains('x/entity.json is a node now: name it node.json'),
      );

      await store.install(
        Stream.value(
          _pack('ha', {
            'lounge/node.json': {
              'id': 'lounge',
              'name': 'Lounge',
              'category': 'light',
            },
            'tile/prefab.json': {
              'id': 'tile',
              'root': {
                'id': 'tile',
                'modules': {
                  'variables': {
                    'source': {
                      'value': 'lounge',
                      'type': 'node',
                      'accepts': ['light'],
                    },
                  },
                  'triggers': {
                    'press': [
                      {'do': 'toggle', 'node': 'lounge'},
                      {'do': 'open', 'node': '{{source.id}}'},
                    ],
                  },
                },
                'children': [
                  {
                    'id': 'state',
                    'modules': {
                      'text': {
                        'text':
                            "{{lounge.state == 'on' ? 'On' : source.label}}",
                      },
                    },
                  },
                ],
              },
            },
          }),
        ),
      );
      final lounge = (await c.read(nodesProvider.future)).byId('ha:lounge')!;
      expect(lounge.name, 'Lounge');
      final prefabs = c.read(prefabsProvider);
      expect(cardFor(prefabs, lounge.category)?.id, 'ha:tile');
      final tile = prefabs['ha:tile']!.root;
      expect(tile.vars['source']?.value, 'ha:lounge');
      expect(tile.on[Trigger.press], [
        const Step('toggle', node: 'ha:lounge'),
        const Step('open', node: '{{source.id}}'),
      ]);
      expect(
        tile.children.single.values('text')?['text'],
        "{{ha:lounge.state == 'on' ? 'On' : source.label}}",
      );
    });

    test('a pack names another only if it requires it', () async {
      final c = container({'sys': system});
      final store = c.read(packStoreProvider);
      final card = {
        'card/prefab.json': {
          'id': 'card',
          'root': {'id': 'card', 'prefab': 'sys:tile'},
        },
      };
      expect(
        (await refused(store, _pack('ha', card))).message,
        contains('does not require'),
      );
      expect(
        (await refused(store, _pack('ha', card, requires: ['base']))).message,
        contains('"base" installed first'),
      );
      await store.install(Stream.value(_pack('ha', card, requires: ['sys'])));
      await c.read(packsProvider.future);
      expect(c.read(prefabsProvider)['ha:card']?.root.prefab, 'sys:tile');

      await store.install(Stream.value(_pack('base', const {})));
      await store.install(
        Stream.value(_pack('lamps', const {}, requires: ['base'])),
      );
      expect((await _refusedDelete(store, 'base')).message, contains('needs'));
    });
  });
}
