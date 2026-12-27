import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/home_screen.dart';
import 'package:openlauncher_engine/view/node_view.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';

String _render(String source, Map<String, Object?> values) =>
    Template.parse(source).render((root) => values[root]);

void main() {
  group('templates', () {
    const values = <String, Object?>{
      'system:media': {'playing': true, 'title': 'Song', 'artist': null},
      'system:weather': {'temperature': 31.5, 'sky': 'rain'},
    };

    test('compare two values', () {
      expect(_render('{{system:weather.temperature > 30}}', values), 'true');
      expect(_render('{{system:weather.temperature <= 30}}', values), 'false');
      expect(_render("{{system:weather.sky == 'rain'}}", values), 'true');
      expect(_render("{{system:weather.sky != 'rain'}}", values), 'false');
    });

    test('say one of two things by which way that falls', () {
      expect(
        _render("{{system:media.playing == true ? 'pause' : 'play'}}", values),
        'pause',
      );
      expect(
        _render(
          "{{system:weather.temperature > 35 ? 'Hot' : 'Fine: ok'}}",
          values,
        ),
        'Fine: ok',
      );
      expect(
        _render(
          "{{system:media.artist ? system:media.artist : system:media.title}}",
          values,
        ),
        'Song',
      );
      expect(_render('{{nothing | default:?}}', values), '?');
      expect(Template.parse("{{a.b == c ? d.e : 'x'}}").roots, {'a', 'c', 'd'});
    });
  });

  group('a variable', () {
    Object? told(Variable variable, [Map<String, Object?> values = const {}]) =>
        variable.result(
          (template) =>
              Template.parse(template).evaluate((root) => values[root]),
        );

    test('is a value, or a template that reads others', () {
      expect(told(const Variable(7)), 7);
      expect(told(const Variable('{{n}} cats'), {'n': 3}), '3 cats');
      expect(told(const Variable('{{n}}'), {'n': 3}), 3);
    });

    test('can be told by what something else is', () {
      const icon = Variable(
        null,
        when: '{{system:weather.condition}}',
        cases: [
          VarCase(VarTest.equals, 'Rainy', '/icons/rain.png'),
          VarCase(VarTest.contains, 'cloud', '/icons/cloud.png'),
          VarCase(VarTest.above, 30, '{{hot}}'),
        ],
        otherwise: '/icons/sun.png',
      );
      Object? when(Object? condition) => told(icon, {
        'system:weather': {'condition': condition},
        'hot': '/icons/hot.png',
      });
      expect(when('Rainy'), '/icons/rain.png');
      expect(when('Partly Cloudy'), '/icons/cloud.png');
      expect(when(31), '/icons/hot.png');
      expect(when('Clear'), '/icons/sun.png');
      expect(Variable.fromJson(icon.toJson()).toJson(), icon.toJson());
    });

    test('is written short where there is nothing more to say', () {
      expect(const Variable('system:app/a').toJson(), 'system:app/a');
      expect(const Variable(3, access: NodeAccess.public).toJson(), {
        'value': 3,
        'access': 'public',
      });
      expect(Variable.fromJson('x').value, 'x');
      expect(
        Variable.fromJson({'value': 1, 'access': 'private'}).access,
        NodeAccess.private,
      );
    });
  });

  group('in the launcher', () {
    late FakeDevice platform;
    ProviderContainer container(Layout layout) {
      platform = FakeDevice([
        InstalledApp(packageName: 'a', label: 'Alpha', isBanner: true),
      ], const []);
      final c = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(LauncherConfig(layout: layout)),
          ),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Layout layout(List<Node> items) => Layout(
      inbox: 'main',
      screens: [
        Screen(
          id: Layout.homeId,
          root: Node.layout(id: 'main', children: items),
        ),
      ],
    );

    test('who may read a variable is as it says', () async {
      final item = drawn(
        'box',
        textModule.name,
        vars: const {
          'secret': Variable('s', access: NodeAccess.private),
          'handed': Variable('h'),
          'open': Variable('o', access: NodeAccess.public),
          'app': Variable(
            'system:app/a',
            type: VarType.node,
            access: NodeAccess.public,
          ),
          'said': Variable('system:app/a'),
        },
      );
      final c = container(layout([item]));
      await c.read(nodesProvider.future);
      final held = c.listen(
        valueProvider((root: 'box', reader: null)),
        (_, _) {},
      );
      addTearDown(held.close);
      final scope = scopeOf(c.read, 'box', item.vars, const {'outer': 1});
      expect(scope.own.keys, {
        readerKey,
        'outer',
        'secret',
        'handed',
        'open',
        'app',
        'said',
      });
      expect(scope.inner.keys, {
        readerKey,
        'outer',
        'handed',
        'open',
        'app',
        'said',
      });
      expect(scope.public.keys, {'open', 'app'});
      expect((scope.own['app']! as Map)['label'], 'Alpha');
      expect(scope.own['said'], 'system:app/a');
      expect(item.handed, ['system:app/a']);
      String reads(String template) =>
          valueText(readTemplate(c.read, template, const {}));
      expect(reads('{{box.open}} {{box.app.label}}'), 'o Alpha');
      expect(reads('[{{box.secret}}{{box.handed}}]'), '[]');
    });

    test('one inside reads those around it, the nearest first', () {
      final c = container(layout(const []));
      final outer = scopeOf(c.read, 'p', const {
        'colour': Variable('red'),
        'size': Variable(1),
      }, const {});
      final inner = scopeOf(c.read, 'c', const {
        'colour': Variable('blue'),
        'both': Variable('{{colour}} {{size}}'),
      }, outer.inner);
      expect(inner.own['both'], 'blue 1');
      expect(outer.own['colour'], 'red');
    });

    test('set while the launcher runs, what reads it follows', () async {
      final item = drawn(
        'lamp',
        textModule.name,
        vars: const {'on': Variable(false, access: NodeAccess.public)},
      );
      final c = container(layout([item]));
      await c.read(nodesProvider.future);
      final seen = <String>[];
      final held = c.listen(
        templateProvider("{{lamp.on == true ? 'lit' : 'dark'}}"),
        (_, next) => seen.add(next),
        fireImmediately: true,
      );
      addTearDown(held.close);
      const flip = Step(
        'launcher://variables/set',
        args: {'var': 'on', 'value': '{{lamp.on == true ? false : true}}'},
      );
      final actions = c.read(actionRunnerProvider);
      await actions.run(flip, caller: 'lamp');
      await pumpEventQueue();
      await actions.run(flip, caller: 'lamp');
      await pumpEventQueue();
      await actions.run(
        const Step(
          'launcher://variables/set',
          args: {'var': 'on', 'value': true, 'of': 'lamp'},
        ),
        caller: 'elsewhere',
      );
      await pumpEventQueue();
      expect(seen, ['dark', 'lit', 'dark', 'lit']);
    });

    test("the launcher's own prefabs are made the same way", () {
      Prefab prefab(String id) =>
          systemPrefabs.firstWhere((prefab) => prefab.id == id);
      for (final own in systemPrefabs) {
        if (own.id != folderPrefabId && own.slots.isEmpty) {
          expect(
            own.vars.keys,
            contains(own.id == 'system:button' ? 'label' : 'source'),
            reason: own.id,
          );
        }
      }
      expect(prefab('system:weather').vars['icon']!.isConditional, isTrue);
      expect(
        prefab('system:now-playing').vars['stateIcon']!.isConditional,
        isTrue,
      );
      for (final own in systemPrefabs) {
        expect(Prefab.fromJson(own.toJson())!.toJson(), own.toJson());
      }
    });

    testWidgets('a prefab draws what its variables come to', (tester) async {
      final playing = FakeDevice(const [], const [])
        ..playing = NowPlaying(
          packageName: 'p',
          appLabel: 'Player',
          title: 'Song',
          artist: 'Band',
          playing: true,
        );
      final item = cardOf(
        'system:media',
        id: 'np',
        prefab: 'system:now-playing',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...launcherOverrides,
            configStoreProvider.overrideWithValue(MemoryConfigStore()),
            capabilitiesProvider.overrideWithValue(playing.capabilities),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 400,
                  height: 80,
                  child: Consumer(
                    builder: (context, ref, _) => switch (ref
                        .watch(nodesProvider)
                        .value
                        ?.where((node) => node.id == 'system:media')
                        .firstOrNull) {
                      null => const SizedBox(),
                      _ => NodeView(node: item),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Song'), findsOneWidget);
      expect(find.text('Band · Player'), findsOneWidget);
      expect(packIcon('material:pause_circle'), findsOneWidget);

      playing.playing = NowPlaying(
        packageName: 'p',
        appLabel: 'Player',
        title: 'Song',
        playing: false,
      );
      playing.notifyNowPlayingChanged();
      await tester.pumpAndSettle();
      expect(find.text('Player'), findsOneWidget);
      expect(packIcon('material:play_arrow'), findsOneWidget);
    });

    testWidgets('a part is shown while its visible expression holds', (
      tester,
    ) async {
      final node = Node.fromJson({
        'id': 'a',
        'modules': {
          'layout': {'mode': 'column'},
          'variables': {
            'n': {'value': 5},
          },
        },
        'children': [
          {
            'id': 'big',
            'modules': {
              'visibility': {'visible': '{{n * 2 > 8}}'},
              'text': {'text': 'Big'},
            },
          },
          {
            'id': 'small',
            'modules': {
              'visibility': {'visible': '{{n <= 3 ? true : false}}'},
              'text': {'text': 'Small'},
            },
          },
          {
            'id': 'always',
            'modules': {
              'text': {'text': 'Always'},
            },
          },
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...launcherOverrides,
            configStoreProvider.overrideWithValue(MemoryConfigStore()),
          ],
          child: MaterialApp(
            home: Scaffold(body: NodeView(node: node)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Big'), findsOneWidget);
      expect(find.text('Small'), findsNothing);
      expect(find.text('Always'), findsOneWidget);
    });

    testWidgets('the editor can show hidden parts faded or leave them out', (
      tester,
    ) async {
      final node = Node.fromJson({
        'id': 'a',
        'modules': {
          'layout': {'mode': 'column'},
        },
        'children': [
          {
            'id': 'flagged',
            'modules': {
              'visibility': {'visible': false},
              'text': {'text': 'Flagged'},
            },
          },
          {
            'id': 'asked',
            'modules': {
              'visibility': {'visible': '{{1 > 2}}'},
              'text': {'text': 'Asked'},
            },
          },
          {
            'id': 'plain',
            'modules': {
              'text': {'text': 'Plain'},
            },
          },
        ],
      });
      Future<void> draw(bool showHidden) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...launcherOverrides,
              configStoreProvider.overrideWithValue(MemoryConfigStore()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: TileFrame(
                  wrap: (node, tile) => tile,
                  showHidden: showHidden,
                  child: NodeView(node: node),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await draw(true);
      expect(find.text('Flagged'), findsOneWidget);
      expect(find.text('Asked'), findsOneWidget);
      expect(find.text('Plain'), findsOneWidget);
      await draw(false);
      expect(find.text('Flagged'), findsNothing);
      expect(find.text('Asked'), findsNothing);
      expect(find.text('Plain'), findsOneWidget);
    });

    testWidgets('a hidden part closes up unless it keeps its space', (
      tester,
    ) async {
      Future<double> where(
        String mode,
        Map<String, Object?> middle, {
        bool flagged = false,
      }) async {
        final node = Node.fromJson({
          'id': 'a',
          'modules': {
            'layout': {'mode': mode, 'columns': 3},
          },
          'children': [
            {
              'id': 'x',
              'modules': {
                'text': {'text': 'A'},
                'sizing': {'w': 1},
              },
            },
            {
              'id': 'y',
              'modules': {
                'visibility': {
                  'visible': flagged ? false : '{{1 > 2}}',
                  ...middle,
                },
                'text': {'text': 'B'},
                'sizing': {'w': 1},
              },
            },
            {
              'id': 'z',
              'modules': {
                'text': {'text': 'C'},
                'sizing': {'w': 1},
              },
            },
          ],
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...launcherOverrides,
              configStoreProvider.overrideWithValue(MemoryConfigStore()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 600,
                    height: 200,
                    child: NodeView(node: node),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getTopLeft(find.text('C')).dx;
      }

      for (final mode in ['flow', 'row']) {
        for (final flagged in [false, true]) {
          final closed = await where(mode, {}, flagged: flagged);
          final kept = await where(mode, {'keep': true}, flagged: flagged);
          expect(closed, lessThan(kept), reason: '$mode $flagged');
        }
      }
    });

    testWidgets('the media card hides itself while nothing is playing', (
      tester,
    ) async {
      final platform = FakeDevice(const [], const []);
      final item = cardOf(
        'system:media',
        id: 'np',
        prefab: 'system:now-playing',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...launcherOverrides,
            configStoreProvider.overrideWithValue(MemoryConfigStore()),
            capabilitiesProvider.overrideWithValue(platform.capabilities),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const Text('Before'),
                  SizedBox(
                    width: 400,
                    height: 80,
                    child: Consumer(
                      builder: (context, ref, _) => switch (ref
                          .watch(nodesProvider)
                          .value
                          ?.where((node) => node.id == 'system:media')
                          .firstOrNull) {
                        null => const SizedBox(),
                        _ => NodeView(node: item),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Before'), findsOneWidget);
      expect(find.text('Nothing is playing'), findsNothing);
      expect(find.byType(InkWell), findsNothing);

      platform.playing = NowPlaying(
        packageName: 'p',
        appLabel: 'Player',
        title: 'Song',
        playing: false,
      );
      platform.notifyNowPlayingChanged();
      await tester.pumpAndSettle();
      expect(find.text('Song'), findsOneWidget);

      platform.playing = null;
      platform.notifyNowPlayingChanged();
      await tester.pumpAndSettle();
      expect(find.text('Song'), findsNothing);
    });

    test('a container and a folder are read by their ids', () async {
      final c = container(
        Layout(
          inbox: 'main',
          screens: [
            Screen(
              id: Layout.homeId,
              root: Node.layout(
                id: 'main',
                name: 'Apps',
                vars: const {
                  'tint': Variable('red', access: NodeAccess.public),
                  'kept': Variable('x'),
                },
                children: [
                  cardOf('system:app/a', id: 'a'),
                  folderOf(
                    'games',
                    title: 'Games',
                    children: [cardOf('system:app/a', id: 'g')],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      await c.read(nodesProvider.future);
      final held = [
        for (final id in ['main', 'games'])
          c.listen(valueProvider((root: id, reader: null)), (_, _) {}),
      ];
      addTearDown(() {
        for (final one in held) {
          one.close();
        }
      });
      String reads(String template) =>
          valueText(readTemplate(c.read, template, const {}));
      expect(
        reads('{{main.title}} {{main.count}} {{main.tint}}'),
        'Apps 1 red',
      );
      expect(reads('[{{main.kept}}]'), '[]');
      expect(
        reads('{{games}} {{games.count}} {{games.open}}'),
        'Games 1 false',
      );
      await c
          .read(actionRunnerProvider)
          .run(
            const Step(
              'launcher://variables/set',
              args: {'var': 'open', 'value': true, 'of': 'games'},
            ),
          );
      expect(reads("{{games.open == true ? 'open' : 'shut'}}"), 'open');
    });

    testWidgets('what is in a container reads the container', (tester) async {
      final platform = FakeDevice([
        InstalledApp(packageName: 'a', label: 'Alpha', isBanner: true),
      ], const []);
      final config = LauncherConfig(
        layout: Layout(
          inbox: 'main',
          screens: [
            Screen(
              id: Layout.homeId,
              root: Node.layout(
                id: 'main',
                columns: 2,
                layout: const {'rowHeight': 200},
                vars: const {'greeting': Variable('Hello')},
                children: [
                  drawn(
                    't',
                    textModule.name,
                    values: const {'text': '{{greeting}} there'},
                    style: const {'fontSize': 14},
                  ),
                ],
              ),
            ),
          ],
        ).normalised(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...launcherOverrides,
            configStoreProvider.overrideWithValue(MemoryConfigStore(config)),
            capabilitiesProvider.overrideWithValue(platform.capabilities),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hello there'), findsOneWidget);
    });
  });
}
