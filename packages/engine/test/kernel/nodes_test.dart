import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_engine/areas/apps/apps_area.dart';
import 'package:openlauncher_engine/areas/clock/tick.dart';
import 'package:openlauncher_engine/areas/screens/layout_service.dart';
import 'package:openlauncher_engine/areas/screens/screen_tree.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/module_views/triggers_view.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

Node _entity(String name, {String? icon}) => thing(
  id: 'system:app/$name',
  category: appCategory,
  label: name,
  data: {
    'package': name,
    if (icon != null) ...{NodePicture.icon: icon, NodePicture.shape: 'icon'},
  },
);

Node _node(String name, {String? icon}) => _entity(name, icon: icon);

Area _saying(List<String> verbs, [List<Object?>? said]) => Area(
  'test',
  operations: (ref) => [
    for (final verb in verbs)
      Operation(
        address: 'launcher://test/$verb',
        label: verb,
        args: const {'what': []},
        run: (call) async {
          said?.add(call.args['what']);
          return 'said';
        },
      ),
  ],
);

void main() {
  group('arrangeNodes', () {
    test('sorts inputs first, then apps, each alphabetically', () {
      final hdmi = thing(
        id: 'system:input/x/HW1',
        category: inputCategory,
        label: 'HDMI 1',
      );
      final nodes = arrangeNodes(
        [_node('Plex'), _node('alpha'), hdmi, _node('Zed')],
        LauncherConfig(),
        order: systemPack.categories.keys,
      );
      expect(nodes.map((c) => c.name), ['HDMI 1', 'alpha', 'Plex', 'Zed']);
    });

    test('a picture override replaces the automatic icon', () {
      final nodes = arrangeNodes(
        [_node('Plex', icon: '/auto.png')],
        LauncherConfig(
          overrides: Overrides({
            'system:app/Plex': _pictured('host://files/c.png'),
          }),
        ),
        fileAt: (id) => '/files/$id',
      );
      expect(nodes.single.data[NodePicture.icon], '/files/c.png');
      expect(nodes.single.data[NodePicture.shape], NodePicture.banner);
    });

    test('a node can show the picture of another', () {
      final nodes = arrangeNodes(
        [
          _node('Plex', icon: '/plex.png'),
          _node('Shim', icon: '/shim.png'),
          _node('Loop', icon: '/loop.png'),
          _node('Lost', icon: '/lost.png'),
        ],
        LauncherConfig(
          overrides: Overrides({
            'system:app/Plex': _pictured('host://files/c.png'),
            'system:app/Shim': _borrowing('system:app/Plex'),
            'system:app/Loop': _borrowing('system:app/Shim'),
            'system:app/Lost': _borrowing('system:app/Gone'),
          }),
        ),
        fileAt: (id) => '/files/$id',
      );
      Node named(String name) =>
          nodes.firstWhere((node) => node.id == 'system:app/$name');
      expect(named('Shim').data[NodePicture.icon], '/files/c.png');
      expect(named('Shim').data[NodePicture.shape], NodePicture.banner);
      expect(named('Shim').name, 'Shim');
      expect(named('Loop').data[NodePicture.icon], '/loop.png');
      expect(named('Lost').data[NodePicture.icon], '/lost.png');
    });

    test('a custom name replaces the label and decides the order', () {
      final nodes = arrangeNodes(
        [_node('Plex'), _node('alpha')],
        LauncherConfig(
          overrides: Overrides({
            'system:app/alpha': {'name': 'Zebra'},
          }),
        ),
      );
      expect(nodes.map((c) => c.name), ['Plex', 'Zebra']);
      expect(nodes.last.id, 'system:app/alpha');
      expect(nodes.map((c) => c.deviceName), ['Plex', 'alpha']);
    });
  });

  group('providers', () {
    late MemoryConfigStore store;
    late FakeDevice platform;
    late ProviderContainer container;

    setUp(() {
      store = MemoryConfigStore(LauncherConfig(layout: homeLayout()));
      platform = FakeDevice([
        InstalledApp(packageName: 'a', label: 'A', isBanner: false),
        InstalledApp(packageName: 'b', label: 'B', isBanner: false),
      ], []);
      container = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(store),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
        ],
      );
      addTearDown(container.dispose);
      container.listen(layoutViewProvider, (_, _) {});
    });

    Future<List<Node>> nodes() async {
      final all = await container.read(nodesProvider.future);
      return [
        for (final item in (await container.read(
          layoutViewProvider.future,
        )).start.root.ownContents)
          if (all.byId(item.handed.firstOrNull) case final node?
              when node.category != launcherCategory)
            node,
      ];
    }

    Future<List<String>> ids() async =>
        (await nodes()).map((c) => c.id).toList();

    test('config changes are persisted and reflected in entities', () async {
      expect(await ids(), ['system:app/a', 'system:app/b']);

      await container.setLayout(homeLayout(['system:app/b', 'system:app/a']));
      expect(await ids(), ['system:app/b', 'system:app/a']);
      expect(store.config.layout.items.expand((i) => i.handed), [
        'system:app/b',
        'system:app/a',
      ]);

      await container.read(layoutServiceProvider).remove(what: 'system:app/b');
      expect(await ids(), ['system:app/a']);
      expect(store.config.layout.removed, {'system:app/b'});
      await container.setLayout(homeLayout(['system:app/b', 'system:app/a']));
      expect(await ids(), ['system:app/b', 'system:app/a']);
      expect(store.config.layout.removed, isEmpty);

      await container.setConfig({
        'overrides': {
          'system:app/a': {'name': 'Films'},
        },
      });
      expect(store.config.overrides, {
        'system:app/a': {'name': 'Films'},
      });
      expect(
        (await container.read(nodesProvider.future)).byId('system:app/a')?.name,
        'Films',
      );
      await container.setConfig({'overrides': <String, Object?>{}});
      expect(store.config.overrides, isEmpty);
    });

    test('entities refresh when the device reports a package change', () async {
      expect(await ids(), ['system:app/a', 'system:app/b']);
      platform.apps = [
        ...platform.apps,
        InstalledApp(packageName: 'c', label: 'C', isBanner: false),
      ];
      platform.notifyAppsChanged();
      await pumpEventQueue();
      expect(await ids(), ['system:app/a', 'system:app/b', 'system:app/c']);
    });

    test('TV inputs become entities, refresh, and switch input', () async {
      platform.inputs = [
        TvInput(id: 'tv/HW15', label: 'HDMI 1', type: TvInputType.hdmi),
      ];
      platform.notifyInputsChanged();
      await pumpEventQueue();
      expect(await ids(), [
        'system:input/tv/HW15',
        'system:app/a',
        'system:app/b',
      ]);

      await container
          .read(actionRunnerProvider)
          .run(const Step('open', node: 'system:input/tv/HW15'));
      expect(platform.launched, ['tv/HW15']);
    });

    test('launching an app entity goes to the platform', () async {
      await container
          .read(actionRunnerProvider)
          .run(const Step('open', node: 'system:app/b'));
      expect(platform.launched, ['b']);
    });

    test(
      'quick actions follow the saved menu and the type of entity',
      () async {
        platform.inputs = [
          TvInput(id: 'tv/HW15', label: 'HDMI 1', type: TvInputType.hdmi),
        ];
        platform.notifyInputsChanged();
        await pumpEventQueue();
        final actions = container.read(actionRunnerProvider);
        final [input, app, _] = await nodes();
        Future<List<String>> offered(Node node) async {
          final view = await container.read(layoutViewProvider.future);
          container
              .read(runtimeVarsProvider.notifier)
              .set('quick-actions', 'source', node.id);
          return [
            for (final item in offeredFor(
              view.container('quick-actions')!,
              container.read,
              await container.read(nodesProvider.future),
            ))
              item.vars['label']!.value! as String,
          ];
        }

        Future<String?> run(String name, [String? node]) =>
            actions.run(Step(name, node: node));

        expect(await offered(app), ['Open', 'App info', 'Uninstall', 'Remove']);
        expect(await offered(input), ['Open', 'Remove']);

        expect(await run('uninstall', app.id), isNull);
        expect(await run('info', app.id), isNull);
        expect(platform.appActions, ['uninstall a', 'info a']);
        final improper = throwsA(isA<ImproperStep>());
        expect(run('uninstall', input.id), improper);
        expect(run('uninstall'), improper);
        expect(run('uninstall', ''), improper);
        expect(run('uninstall', 'system:app/gone'), improper);
        expect(run('teleport', app.id), improper);
        expect(run('tvSettings'), improper);
        expect(run('playPause'), improper);
        expect(
          actions.run(const Step('remove', args: {'what': 'system:app/a'})),
          improper,
        );
        await pumpEventQueue();
        expect(platform.appActions, hasLength(2));

        await run('open', app.id);
        expect(platform.launched.last, 'a');

        await actions.run(
          const Step(
            'launcher://layout/remove',
            args: {'screen': 'system:home', 'what': 'system:app/a'},
          ),
        );
        expect(await ids(), ['system:input/tv/HW15', 'system:app/b']);
        expect(
          actions.run(
            const Step('remove', node: 'layout', args: {'what': 'x'}),
          ),
          improper,
        );
        expect(
          await actions.run(
            const Step(
              'launcher://layout/add',
              args: {'screen': 'system:home', 'what': 'system:app/a'},
            ),
          ),
          contains('A'),
        );
        expect(await ids(), [
          'system:input/tv/HW15',
          'system:app/b',
          'system:app/a',
        ]);
        final layout = container.read(configProvider).value!.layout;
        final added = layout.container(layout.inbox)!.children.last;
        expect(added.prefab, cardPrefabId);
        expect(added.handed, ['system:app/a']);
        expect(
          await actions.run(
            const Step(
              'launcher://layout/add',
              args: {
                'screen': 'system:home',
                'what': 'system:app/b',
                'to': 'no',
              },
            ),
          ),
          contains('no'),
        );
      },
    );

    test('a thing does what was set for it, else the usual for its type', () {
      final node = cardOf('system:app/a', id: 'a');
      Triggers does(Node item) =>
          resolved(item, {cardPrefabId: systemPrefabs.first}).on;
      expect(node.on, isEmpty);
      expect(does(node), {
        Trigger.press: [const Step('open', node: '{{source.id}}')],
        Trigger.hold: [
          const Step(
            'launcher://variables/set',
            args: {
              'of': 'quick-actions',
              'var': 'source',
              'value': '{{source.id}}',
            },
          ),
          const Step(
            'launcher://variables/set',
            args: {'of': 'quick-actions', 'var': 'open', 'value': true},
          ),
        ],
      });
      final quiet = Node.fromJson({
        ...node.toJson(),
        'modules': {
          ...node.modules,
          'triggers': {
            'hold': <Object?>[],
            'focus': [
              {
                'do': 'system:media',
                'with': {'command': 'pause'},
              },
              {'no': 'name'},
            ],
            'shake': [
              {'do': 'open'},
            ],
          },
        },
      });
      expect(does(quiet), {
        Trigger.press: [const Step('open', node: '{{source.id}}')],
        Trigger.hold: <Step>[],
        Trigger.focus: [
          const Step('system:media', args: {'command': 'pause'}),
        ],
      });
      expect(Node.fromJson(quiet.toJson()).on, quiet.on);
      expect(node.toJson().containsKey('on'), isFalse);
    });
  });

  group('what an entity can do', () {
    ProviderContainer container(List<Node> own) {
      final container = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(LauncherConfig(nodes: own)),
          ),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(
              [InstalledApp(packageName: 'a', label: 'A', isBanner: true)],
              [TvInput(id: 'x', label: 'X', type: TvInputType.hdmi)],
            ).capabilities,
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('is its own to define, by the names actions go by', () async {
      final c = container(const []);
      final all = await c.read(nodesProvider.future);
      final app = all.byId('system:app/a')!,
          input = all.byId('system:input/x')!;
      expect(app.actions.keys, ['open', 'info', 'uninstall']);
      expect(input.actions.keys, ['open']);
      expect(app.actions['open']!.operation, 'os://apps/launch');
      expect(input.actions['open']!.operation, 'os://inputs/switch');
      for (final MapEntry(key: action, value: owner) in const {
        'access': 'system:device',
        'tvSettings': 'system:device',
        'playPause': 'system:media',
        'check': 'system:updates',
      }.entries) {
        expect(all.byId(owner)!.actions, contains(action), reason: action);
        expect(app.actions, isNot(contains(action)), reason: action);
      }
      final operations = c.read(operationsProvider);
      expect(
        {for (final operation in operations.all) operation.address},
        containsAll({
          for (final node in all)
            for (final action in node.actions.values) action.operation,
        }),
      );
    });

    test('every operation is at an address on the TV or the launcher', () {
      final c = container(const []);
      for (final operation in c.read(operationsProvider).all) {
        expect(
          operation.address,
          matches(RegExp(r'^(os|launcher)://[a-z]+/[a-z]+$')),
        );
        expect(operation.onDevice, operation.address.startsWith('os://'));
      }
      expect(Operation.areaOf('os://apps/launch'), 'os://apps');
      final registry = c.read(operationsProvider);
      expect(registry.groups, containsAll(['os://apps', 'launcher://overlay']));
      expect(registry.inGroup('launcher://overlay').map((one) => one.address), [
        'launcher://overlay/open',
        'launcher://overlay/close',
      ]);
    });

    test('a step may call an address itself', () async {
      final c = container(const []);
      final actions = c.read(actionRunnerProvider);
      final step = Step.fromJson({
        'do': 'os://apps/launch',
        'with': {'package': 'a'},
      })!;
      expect(step.isAddress, isTrue);
      expect(step.toJson(), {
        'do': 'os://apps/launch',
        'with': {'package': 'a'},
      });
      expect(Step.fromJson({'run': 'launchApp'}), isNull);
      await actions.run(step);
      expect((c.read(capabilitiesProvider).apps! as FakeDevice).launched, [
        'a',
      ]);
      expect(isProper(step, const []), isTrue);
      expect(
        () => actions.run(const Step('os://apps/nothing')),
        throwsA(isA<ImproperStep>()),
      );
    });

    test('two of a category need not do the same', () async {
      const lamp = Action(
        operation: 'launcher://variables/set',
        bound: {'of': 'lamps'},
      );
      final c = container([
        thing(
          id: 'desk',
          category: 'lamp',
          label: 'Desk',
          actions: {
            'toggle': lamp,
            'dim': Action(
              operation: 'launcher://variables/set',
              bound: const {'of': 'lamps', 'var': 'desk'},
              args: const {'value': []},
              label: 'Dim',
            ),
          },
        ),
        thing(
          id: 'hall',
          category: 'lamp',
          label: 'Hall',
          actions: {'toggle': lamp},
        ),
      ]);
      final all = await c.read(nodesProvider.future);
      const dim = Step(
        'dim',
        node: 'desk',
        args: {'value': 40, 'var': 'other'},
      );
      expect(isProper(dim, all), isTrue);
      expect(
        isProper(const Step('dim', node: 'hall', args: {'value': 40}), all),
        isFalse,
      );
      expect(actionsOf('desk', all).keys, ['toggle', 'dim']);
      expect(actionsOf('hall', all).keys, ['toggle']);
      expect(actionsOf(sourceNode, all).keys, containsAll(['dim', 'open']));
      expect(
        retargeted(dim, 'hall', 'toggle', actionsOf('hall', all)['toggle']),
        const Step('toggle', node: 'hall'),
      );
      await c.read(actionRunnerProvider).run(dim);
      expect(c.read(runtimeVarsProvider), {
        'lamps': {'desk': 40},
      });
      expect(
        c
            .read(actionRunnerProvider)
            .run(const Step('dim', node: 'hall', args: {'value': 40})),
        throwsA(isA<ImproperStep>()),
      );
    });

    test('an action binds what it runs with from its own values', () async {
      final platform = FakeDevice(const [], const []);
      final c = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(
              LauncherConfig(
                nodes: [
                  thing(
                    id: 'plex',
                    category: 'shortcut',
                    label: 'Plex',
                    data: {'package': 'com.plexapp'},
                    actions: {
                      'open': Action(
                        operation: 'os://apps/launch',
                        bound: {'package': '{{self.package}}'},
                      ),
                      'lost': Action(operation: 'teleport'),
                    },
                  ),
                ],
              ),
            ),
          ),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
        ],
      );
      addTearDown(c.dispose);
      final actions = c.read(actionRunnerProvider);
      await actions.run(
        const Step('open', node: 'plex', args: {'package': 'x'}),
      );
      expect(platform.launched, ['com.plexapp']);
      expect(
        actions.run(const Step('lost', node: 'plex')),
        throwsA(
          isA<ImproperStep>().having(
            (e) => e.message,
            'message',
            contains('teleport'),
          ),
        ),
      );
    });

    test('an entity is one shape, saved or sent', () {
      final made = thing(
        id: 'desk',
        category: 'lamp',
        label: 'Desk',
        name: 'Desk lamp',
        data: {'room': 'study'},
        fetch: NodeSource.inline({'url': 'http://ha/desk', 'every': 30}),
        inbox: true,
        actions: {
          'dim': Action(
            operation: 'launcher://variables/set',
            bound: {'var': 'desk'},
            args: {
              'value': ['10', '50'],
            },
            label: 'Dim',
            icon: 'light',
          ),
        },
      );
      expect(Node.fromJson(made.toJson()).toJson(), made.toJson());
      expect(
        made.actions.map((name, action) => MapEntry(name, action.toJson())),
        {
          'dim': {
            'do': 'launcher://variables/set',
            'with': {'var': 'desk'},
            'args': {
              'value': ['10', '50'],
            },
            'label': 'Dim',
            'icon': 'light',
          },
        },
      );
    });

    test('operations come from areas, and none twice', () {
      Operations of(List<Area> areas) {
        final c = ProviderContainer(
          overrides: [areasProvider.overrideWithValue(areas)],
        );
        addTearDown(c.dispose);
        return c.read(operationsProvider);
      }

      final one = _saying(['a', 'b']), two = _saying(['c']);
      expect(of([one, two]).all.map((operation) => operation.address), [
        'launcher://test/a',
        'launcher://test/b',
        'launcher://test/c',
      ]);
      expect(of([one])['launcher://test/b'], isNotNull);
      expect(of([one])['launcher://test/c'], isNull);
      expect(
        () => of([
          one,
          _saying(['b']),
        ]),
        throwsA(isA<ProviderException>()),
      );
    });

    test('a new group of operations is an area, and all it takes', () async {
      final said = <Object?>[];
      final platform = FakeDevice(const [], const []);
      final c = ProviderContainer(
        overrides: [
          ...launcherOverridesWith(
            areas: [
              appsArea,
              _saying(['say'], said),
            ],
          ),
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(
              LauncherConfig(
                prefabs: [
                  Prefab(
                    id: 'lamp-card',
                    name: 'Lamp',
                    root: Node.layout(
                      id: 'root',
                      vars: const {
                        'source': Variable(
                          null,
                          type: VarType.node,
                          accepts: ['lamp'],
                        ),
                      },
                    ),
                  ),
                ],
                nodes: [
                  thing(
                    id: 'desk',
                    category: 'lamp',
                    label: 'Desk',
                    data: {'room': 'study', 'on': true, 'brightness': 40},
                    inbox: true,
                    actions: {
                      'toggle': Action(
                        operation: 'launcher://test/say',
                        bound: {'what': '{{self.label}} in the {{self.room}}'},
                      ),
                    },
                  ),
                ],
              ),
            ),
          ),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
        ],
      );
      addTearDown(c.dispose);
      final all = await c.read(nodesProvider.future);
      expect(all.last.id, 'desk');
      final view = await c.read(layoutViewProvider.future);
      expect(
        view.start.root.ownContents.map((entry) => entry.handed.firstOrNull),
        contains('desk'),
      );
      final read = c.listen(templateProvider('{{desk}}'), (_, _) {});
      addTearDown(read.close);
      expect(c.read(valueProvider((root: 'desk', reader: null))), {
        'text': 'Desk',
        'id': 'desk',
        'label': 'Desk',
        'category': 'lamp',
        'room': 'study',
        'on': true,
        'brightness': 40,
      });
      expect(
        await c
            .read(actionRunnerProvider)
            .run(const Step('toggle', node: 'desk')),
        'said',
      );
      expect(said, ['Desk in the study']);
    });
  });

  group('entities that provide data', () {
    late FakeDevice platform;
    ProviderContainer container() {
      platform = FakeDevice([
        InstalledApp(packageName: 'a', label: 'A', isBanner: true),
      ], const []);
      final container = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
          nowProvider.overrideWithValue(() => DateTime(2026, 10, 11, 15, 4, 9)),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    Future<Map<Object?, Object?>> data(ProviderContainer c, String id) async {
      final held = c.listen(valueProvider((root: id, reader: null)), (_, _) {});
      addTearDown(held.close);
      await c.read(nodesProvider.future);
      await pumpEventQueue();
      return c.read(valueProvider((root: id, reader: null)))! as Map;
    }

    test('the launcher has its own, which are not put on the screen', () async {
      final c = container();
      final all = await c.read(nodesProvider.future);
      expect(all.map((node) => node.id), [
        'system:app/a',
        'system:settings',
        'system:clock',
        'system:device',
        'system:media',
        'system:updates',
      ]);
      final view = await c.read(layoutViewProvider.future);
      expect(
        view.start.root.ownContents.map((entry) => entry.handed.firstOrNull),
        ['system:app/a', 'system:settings'],
      );
      expect((await data(c, 'system:clock'))['time'], '15:04');
      expect((await data(c, 'system:clock'))['weekday'], 'Sunday');
    });

    test(
      'an app says what it is, and leaves how it is shown to others',
      () async {
        final app = await data(container(), 'system:app/a');
        expect((app['label'], app['category']), ('A', appCategory));
        expect(app['package'], isA<String>());
        expect(app.keys, isNot(contains('fit')));
        expect(app.keys, isNot(contains('pad')));
      },
    );

    test('the media player says what plays and is told what to do', () async {
      final c = container();
      expect((await data(c, 'system:media'))['playing'], isFalse);
      platform.playing = NowPlaying(
        packageName: 'p',
        appLabel: 'Player',
        title: 'Song',
        playing: true,
      );
      platform.notifyNowPlayingChanged();
      await pumpEventQueue();
      final media = await data(c, 'system:media');
      expect(
        (media['title'], media['app'], media['text']),
        ('Song', 'Player', 'Song'),
      );
      final all = await c.read(nodesProvider.future);
      final player = all.firstWhere((node) => node.id == 'system:media');
      final app = all.first;
      final actions = c.read(actionRunnerProvider);
      expect(player.actions, contains('next'));
      expect(app.actions, isNot(contains('next')));
      await actions.run(const Step('next', node: 'system:media'));
      await actions.run(const Step('playPause', node: 'system:media'));
      expect(
        actions.run(Step('playPause', node: app.id)),
        throwsA(isA<ImproperStep>()),
      );
      expect(platform.mediaCommands, [
        MediaCommand.next,
        MediaCommand.playPause,
      ]);
    });
  });
}

Map<String, Object?> _pictured(String file) => {
  'modules': {
    'variables': {
      NodePicture.icon: {'value': file},
      NodePicture.shape: {'value': NodePicture.banner},
    },
  },
};

Map<String, Object?> _borrowing(String id) => {
  'modules': {
    'variables': {
      for (final key in const [NodePicture.icon, NodePicture.shape])
        key: {'value': NodePicture.borrowed(id, key)},
    },
  },
};
