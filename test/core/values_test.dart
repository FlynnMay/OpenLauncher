import 'dart:convert';

import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/operations/operations.dart';
import 'package:openlauncher/core/values/values.dart';
import 'package:openlauncher/core/variables/variables.dart';
import 'package:openlauncher/editor/settings/user_node_form.dart';
import 'package:openlauncher/features/components/marquee.dart';
import 'package:openlauncher/features/modules/drawers.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/sources/sources.dart';

import '../support/packs.dart';
import '../support/things.dart';

String _render(String source, Map<String, Object?> values) =>
    Template.parse(source).render((root) => values[root]);

Node _fixed(String id, String text, {String? name}) => thing(
  id: id,
  category: userCategory,
  label: name ?? id,
  data: {'text': text},
);

Node _asked(String id, String url, {int every = 60, String? name}) => thing(
  id: id,
  category: userCategory,
  label: name ?? id,
  fetch: NodeSource.inline({'url': url, 'every': every}),
);

void main() {
  group('templates', () {
    const values = <String, Object?>{
      'lounge': {
        'state': '21.46',
        'attributes': {
          'friendly_name': 'Lounge',
          'readings': [3, 4.0, 5.5],
        },
      },
      'system:weather': {'text': '18°', 'temperature': 17.6},
      'updated': 1760140800,
    };

    test('plain text stands as it is', () {
      expect(_render('Hello', values), 'Hello');
      expect(Template.parse('Hello').roots, isEmpty);
    });

    test('a path reaches into a value', () {
      expect(_render('{{lounge.state}}°', values), '21.46°');
      expect(
        _render('{{ lounge.attributes.friendly_name }}', values),
        'Lounge',
      );
      expect(_render('{{lounge.attributes.readings[1]}}', values), '4');
      expect(_render('{{lounge.attributes.readings.2}}', values), '5.5');
      expect(
        Template.parse('{{lounge.state}} {{system:weather}} {{a-b.c}}').roots,
        {'lounge', 'system:weather', 'a-b'},
      );
    });

    test('a thing of several parts reads by its text', () {
      expect(_render('{{system:weather}}', values), '18°');
      expect(_render('{{lounge}}', values), '');
    });

    test('what there is none of reads as nothing', () {
      expect(_render('[{{nothing.at.all}}]', values), '[]');
      expect(_render('[{{lounge.attributes.readings[9]}}]', values), '[]');
      expect(_render('{{nothing | default:Idle}}', values), 'Idle');
      expect(_render('{{nothing | default:"a b"}}', values), 'a b');
    });

    test('get reads a table by a key that is itself a value', () {
      final values = {
        'tables': {
          'sky': {'3': 'cloudy'},
          'list': ['a', 'b'],
        },
        'code': 3,
      };
      expect(_render('{{get(tables.sky, code)}}', values), 'cloudy');
      expect(_render('{{get(tables.sky, 4) ?? \'rain\'}}', values), 'rain');
      expect(_render('{{get(tables.list, 1)}}', values), 'b');
    });

    test('pipes change how a value reads', () {
      expect(_render('{{lounge.state | round}}', values), '21');
      expect(_render('{{lounge.state | round:1}}', values), '21.5');
      expect(
        _render(
          '{{system:weather.temperature | times:1.8 | plus:32 | round}}',
          values,
        ),
        '64',
      );
      expect(
        _render('{{lounge.attributes.friendly_name|upper}}', values),
        'LOUNGE',
      );
      expect(
        _render('{{lounge.attributes.friendly_name|lower}}', values),
        'lounge',
      );
      // Not for this type of value, or unknown: as it was.
      expect(
        _render('{{lounge.attributes.friendly_name|round}}', values),
        'Lounge',
      );
      expect(_render('{{lounge.state|sparkle}}', values), '21.46');
    });

    test('a time is written to a pattern', () {
      final time = DateTime(2026, 10, 11, 15, 4, 9);
      expect(formatDateTime(time, 'HH:mm:ss'), '15:04:09');
      expect(formatDateTime(time, 'h:mm a'), '3:04 pm');
      expect(
        formatDateTime(time, "EEE d MMM yyyy 'at' H"),
        'Sun 11 Oct 2026 at 15',
      );
      expect(
        _render('{{t | format:h:mm a}}', {
          't': {'epoch': time.millisecondsSinceEpoch},
        }),
        '3:04 pm',
      );
      expect(
        _render('{{t | format:yyyy}}', {'t': '2031-02-03T04:05:06'}),
        '2031',
      );
    });

    test('sums are worked out', () {
      const v = <String, Object?>{'n': 7, 'level': 0.456, 'name': 'Ann'};
      expect(_render('{{n + 3}}', v), '10');
      expect(_render('{{n - 2 * 3}}', v), '1');
      expect(_render('{{(n - 2) * 3}}', v), '15');
      expect(_render('{{n / 2}}', v), '3.5');
      expect(_render('{{n % 4}}', v), '3');
      expect(_render('{{-n}}', v), '-7');
      expect(_render('{{round(level * 100)}}%', v), '46%');
      expect(_render('{{round(level * 100, 1)}}', v), '45.6');
      expect(_render('{{max(n, 9, 2)}} {{min(n, 9, 2)}}', v), '9 2');
      expect(_render('{{clamp(n, 0, 5)}}', v), '5');
      expect(_render('{{floor(level * 10)}} {{ceil(level * 10)}}', v), '4 5');
      expect(_render('{{abs(0 - n)}}', v), '7');
      // Not a number, or divided by nothing: nothing.
      expect(_render('[{{name * 2}}]', v), '[]');
      expect(_render('[{{n / 0}}]', v), '[]');
      expect(_render('{{name + n}}', v), 'Ann7');
      expect(_render('{{upper(name)}}', v), 'ANN');
    });

    test('conditions combine', () {
      const v = <String, Object?>{'a': true, 'b': false, 'n': 5, 'e': ''};
      expect(_render('{{a && !b}}', v), 'true');
      expect(_render('{{a && b}}', v), 'false');
      expect(_render('{{b || n > 3}}', v), 'true');
      expect(_render("{{e || 'none'}}", v), 'none');
      expect(_render("{{e ?? 'none'}}", v), 'none');
      expect(_render("{{n ?? 'none'}}", v), '5');
      expect(_render("{{n > 3 && n < 9 ? 'in' : 'out'}}", v), 'in');
      expect(_render("{{if(n > 9, 'big', 'small')}}", v), 'small');
      // Ternaries nest to the right.
      expect(_render("{{n < 3 ? 'low' : n < 8 ? 'mid' : 'high'}}", v), 'mid');
      expect(_render("{{(n + 1) * 2 == 12 ? 'yes' : 'no'}}", v), 'yes');
      expect(Template.parse('{{a && b || c + d.e}}').roots, {
        'a',
        'b',
        'c',
        'd',
      });
    });

    test('what does not parse reads as nothing and says why', () {
      expect(_render('[{{n +}}]', const {'n': 1}), '[]');
      expect(Template.parse('{{n +}}').problem, isNotNull);
      expect(Template.parse("{{'open}}").problem, isNotNull);
      expect(Template.parse('{{sparkle(1)}}').problem, isNotNull);
      expect(Template.parse('{{round()}}').problem, isNotNull);
      expect(Template.parse('{{(1 + 2}}').problem, isNotNull);
      expect(Template.parse('{{n + 1}} and {{n}}').problem, isNull);
      // A pipe still follows the whole expression.
      expect(_render('{{n * 2 | default:x}}', const {'n': 4}), '8');
      expect(_render('{{a || b | upper}}', const {'a': '', 'b': 'q'}), 'Q');
    });

    test('every single thing in a value has a path', () {
      expect(valuePaths('lounge', values['lounge']), {
        'lounge.state': '21.46',
        'lounge.attributes.friendly_name': 'Lounge',
        'lounge.attributes.readings[0]': 3,
        'lounge.attributes.readings[1]': 4.0,
        'lounge.attributes.readings[2]': 5.5,
      });
      for (final path in valuePaths('lounge', values['lounge']).keys) {
        expect(_render('{{$path}}', values), isNotEmpty);
      }
    });
  });

  group("the user's nodes", () {
    test('are saved and read back, the unreadable left out', () {
      final nodes = [
        _asked('lounge', 'http://ha/x', every: 30, name: 'Lounge'),
        _fixed('motto', 'Hi'),
      ];
      final saved = [for (final node in nodes) node.toJson()];
      expect([for (final one in userNodesFromJson(saved)) one.toJson()], saved);
      expect(
        userNodesFromJson([
          ...saved,
          saved.first, // The same id again.
          {'id': 'Not An Id'},
          {'id': 'self'},
          {'name': 'No id'},
          'nonsense',
          {
            'id': 'fast',
            'modules': {
              'source': {
                'inline': {'url': 'http://x.test', 'every': 1},
              },
            },
          },
        ]).map((node) => (node.id, node.source?.resolved?.every)),
        [('lounge', 30), ('motto', null), ('fast', WebFetch.minEvery)],
      );
    });

    test('only web addresses are asked', () {
      expect(_asked('a', 'https://x.test/y').source?.resolved, isNotNull);
      expect(_asked('a', 'file:///etc/passwd').source?.resolved, isNull);
      expect(_asked('a', 'x.test').source?.resolved, isNull);
      expect(_fixed('a', 'https://x.test/y').source, isNull);
    });

    test('are kept in the config', () async {
      final store = MemoryConfigStore();
      final container = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      final config = container.read(configProvider.notifier);
      final layout = jsonEncode(
        (await container.read(configProvider.future)).layout,
      );
      await config.patch({
        'nodes': [
          {
            'id': 'motto',
            'modules': {
              'variables': {
                'text': {'value': 'Hi', 'access': 'public'},
              },
            },
          },
          // Not a name of its own: one templates read.
          {'id': 'self'},
        ],
        // Not set this way: left alone.
        'layout': {'screens': []},
      });
      expect(jsonEncode(store.config.layout), layout);
      final read = LauncherConfig.fromJson(store.config.toJson());
      expect(read.nodes.map((node) => node.id), ['motto']);
      expect(store.config.nodes, hasLength(1));
    });

    test('the form keeps what it does not show, and makes actions', () {
      final operations = [
        Operation(
          address: 'os://apps/launch',
          label: 'Open an app',
          args: const {'package': []},
          run: (run) async => null,
        ),
        Operation(
          address: 'os://media/command',
          label: 'Tell the media player',
          args: const {
            'command': ['next', 'previous'],
          },
          run: (run) async => null,
        ),
      ];
      final made = thing(
        id: 'plex',
        category: 'shortcut',
        label: 'Plex',
        data: {'text': 'Plex', 'colour': 'orange'},
        actions: {
          'open': Action(
            operation: 'os://apps/launch',
            bound: {'package': 'com.plexapp'},
            label: 'Open',
            icon: 'play',
          ),
          'tell': Action(
            operation: 'os://media/command',
            args: {
              'command': ['next', 'previous'],
            },
          ),
        },
      );
      final form = userNodeToForm(made);
      expect(
        userNodeFromForm(form, operations, was: made).toJson(),
        made.toJson(),
      );
      // Binding an argument takes it from what a step may say.
      final bound = userNodeFromForm(
        {
          ...form,
          'type': 'http',
          'url': 'http://x.test',
          'actions': [
            {
              'name': 'skip',
              'operation': 'os://media/command',
              'with:command': 'next',
            },
            {'name': 'skip', 'operation': 'os://apps/launch'},
            {'name': '', 'operation': 'os://apps/launch'},
          ],
        },
        operations,
        was: made,
      );
      expect(bound.actions, const {
        'skip': Action(
          operation: 'os://media/command',
          bound: {'command': 'next'},
        ),
      });
      expect(bound.source?.resolved?.every, 60);
      expect(bound.data, {'colour': 'orange'});
    });
  });

  group('values', () {
    late FakeLauncherPlatform platform;
    late List<WebFetch> asked;
    var answerAfter = Duration.zero;

    ProviderContainer container(LauncherConfig config) {
      platform = FakeLauncherPlatform(const [], const []);
      asked = [];
      final container = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore(config)),
          launcherPlatformProvider.overrideWithValue(platform),
          nowProvider.overrideWithValue(() => DateTime(2026, 10, 11, 15, 4, 9)),
          webFetcherProvider.overrideWithValue((fetch) async {
            asked.add(fetch);
            if ('${fetch.address}'.contains('broken')) throw Exception('No');
            if (fetch.address.host == 'api.open-meteo.com') {
              await Future<void>.delayed(answerAfter);
              return {
                'current': {'temperature_2m': 17.6, 'weather_code': 2},
                'daily': {
                  'temperature_2m_max': [22.0],
                  'temperature_2m_min': [9.0],
                },
              };
            }
            return {
              'state': '21.46',
              'list': [1, 2],
            };
          }),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    /// How [template] reads once what it is made of has arrived.
    Future<String> reads(ProviderContainer container, String template) async {
      final provider = templateProvider(template);
      final held = container.listen(provider, (_, _) {});
      addTearDown(held.close);
      await container.read(configProvider.future);
      await pumpEventQueue();
      return container.read(provider);
    }

    test('the launcher has the time and the date', () async {
      final c = container(LauncherConfig());
      expect(await reads(c, '{{system:clock.time}}'), '15:04');
      expect(
        await reads(
          c,
          '{{system:clock.hour12}}:{{system:clock.minute}} {{system:clock.ampm}}',
        ),
        '3:4 pm',
      );
      expect(
        await reads(c, '{{system:clock | format:hh:mm:ss a}}'),
        '03:04:09 pm',
      );
      expect(await reads(c, '{{system:clock.date}}'), 'Sunday 11 October');
      expect(
        await reads(c, '{{system:clock.monthName}} {{system:clock.year}}'),
        'October 2026',
      );
    });

    test('what is playing, and nothing when nothing is', () async {
      final c = container(LauncherConfig());
      const template = '{{system:media.title | default:Silence}}';
      expect(await reads(c, template), 'Silence');
      platform.playing = NowPlaying(
        packageName: 'p',
        appLabel: 'Player',
        title: 'Song',
        artist: 'Band',
        playing: true,
      );
      platform.notifyNowPlayingChanged();
      expect(await reads(c, template), 'Song');
      expect(
        await reads(c, '{{system:media.artist}} on {{system:media.app}}'),
        'Band on Player',
      );
    });

    test('the weather, once the System pack has a location', () async {
      var c = container(LauncherConfig());
      expect(await reads(c, '[{{system:weather}}]'), '[]');
      expect(
        asked.where((fetch) => fetch.address.host == 'api.open-meteo.com'),
        isEmpty,
      );
      c = container(
        LauncherConfig(
          overrides: packOverrides({
            'system': {
              'location': {
                'name': 'Perth',
                'latitude': -31.95,
                'longitude': 115.86,
              },
              'unit': 'fahrenheit',
            },
          }),
        ),
      );
      expect(
        await reads(
          c,
          '{{system:weather}} {{system:weather.description}} '
          '{{system:weather.high|round}} {{system:weather.sky}} '
          '{{system:weather.location}}',
        ),
        '18° Partly cloudy 22 partlyCloudy Perth',
      );
      final forecast = asked.singleWhere(
        (fetch) => fetch.address.host == 'api.open-meteo.com',
      );
      expect(forecast.address.queryParameters['latitude'], '-31.95');
      expect(
        forecast.address.queryParameters['temperature_unit'],
        'fahrenheit',
      );
    });

    test('a card asks the weather for a location of its own', () async {
      final c = container(
        LauncherConfig(
          overrides: packOverrides({
            'system': {
              'location': {
                'name': 'Perth',
                'latitude': -31.95,
                'longitude': 115.86,
              },
            },
          }),
        ),
      );
      Future<Object?> askedWith(Map<String, Object?> args) async {
        final provider = nodeDataWithProvider((
          id: 'system:weather',
          args: jsonEncode(args),
        ));
        final held = c.listen(provider, (_, _) {});
        addTearDown(held.close);
        await c.read(configProvider.future);
        await pumpEventQueue();
        return c.read(provider);
      }

      final broome = {'name': 'Broome', 'latitude': -17.96, 'longitude': 122.2};
      final there = await askedWith({'location': broome}) as Map;
      expect(there['location'], 'Broome');
      expect(
        asked.map((fetch) => fetch.address.queryParameters['latitude']),
        contains('-17.96'),
      );
      // The same location again is the same fetch.
      final before = asked.length;
      await askedWith({'location': broome});
      expect(asked.length, before);
      // Nothing given is the setting.
      expect(await reads(c, '{{system:weather.location}}'), 'Perth');
    });

    test('a card gives its entity the arguments its variables hold', () async {
      final c = container(
        LauncherConfig(
          overrides: packOverrides({
            'system': {
              'location': {
                'name': 'Perth',
                'latitude': -31.95,
                'longitude': 115.86,
              },
            },
          }),
        ),
      );
      final broome = {'name': 'Broome', 'latitude': -17.96, 'longitude': 122.2};
      Map<String, Variable> card(Object? location) => {
        'location': Variable(
          location,
          type: VarType.field,
          field: 'system:location',
        ),
        'source': const Variable(
          'system:weather',
          type: VarType.entity,
          args: {'location': '{{location}}'},
        ),
      };
      // What the card asks for is kept while it is read.
      for (final provider in [
        nodeDataWithProvider((
          id: 'system:weather',
          args: jsonEncode({'location': broome}),
        )),
      ]) {
        final held = c.listen(provider, (_, _) {});
        addTearDown(held.close);
      }
      await reads(c, '{{system:weather.location}}');
      await pumpEventQueue();
      Object? sourceOf(Object? location) =>
          (scopeOf(c.read, 'card', card(location), const {}).own['source']
              as Map)['location'];
      expect(sourceOf(broome), 'Broome');
      // Nothing chosen on the card is the System setting's.
      expect(sourceOf(''), 'Perth');
    });

    test('a card with no weather to show is not its entity id', () {
      final c = container(LauncherConfig());
      final scope = scopeOf(c.read, 'card', const {
        'source': Variable(
          'system:weather',
          type: VarType.entity,
          args: {'location': '{{location}}'},
        ),
      }, const {});
      expect(scope.own['source'], isNull);
    });

    test(
      'taking the location away drops the weather and still answers',
      () async {
        final c = container(
          LauncherConfig(
            overrides: packOverrides({
              'system': {
                'location': {
                  'name': 'Perth',
                  'latitude': -31.95,
                  'longitude': 115.86,
                },
              },
            }),
          ),
        );
        final held = c.listen(nodesProvider, (_, _) {});
        addTearDown(held.close);
        expect(await reads(c, '{{system:weather.location}}'), 'Perth');
        await c.read(configProvider.notifier).patch({
          'overrides': packOverrides({'system': <String, Object?>{}}),
        });
        final nodes = await c
            .read(nodesProvider.future)
            .timeout(const Duration(seconds: 5));
        expect(nodes.where((node) => node.id == 'system:weather'), isEmpty);
      },
    );

    test('cards that ask alike share one fetch, however they say it', () async {
      final perth = {'name': 'Perth', 'latitude': -31.95, 'longitude': 115.86};
      final c = container(
        LauncherConfig(
          overrides: packOverrides({
            'system': {'location': perth},
          }),
        ),
      );
      Future<void> ask(Map<String, Object?> args) async {
        final provider = nodeDataWithProvider((
          id: 'system:weather',
          args: jsonEncode(args),
        ));
        final held = c.listen(provider, (_, _) {});
        addTearDown(held.close);
        await c.read(configProvider.future);
        await pumpEventQueue();
        expect(c.read(provider), isNotNull);
      }

      final broome = {'name': 'Broome', 'latitude': -17.96, 'longitude': 122.2};
      List<String?> latitudes() => [
        for (final fetch in asked)
          if (fetch.address.host == 'api.open-meteo.com')
            fetch.address.queryParameters['latitude'],
      ];
      // The setting's own location is fetched for the weather entity.
      await c.read(nodesProvider.future);
      await pumpEventQueue();
      expect(latitudes(), ['-31.95']);
      await ask({'location': broome});
      await ask({'location': broome, 'unit': 'celsius'});
      await ask({'unit': 'celsius', 'location': broome});
      expect(latitudes(), ['-31.95', '-17.96']);
      // A card that picks the setting's own location is that one too.
      await ask({'location': perth});
      expect(latitudes(), ['-31.95', '-17.96']);
    });

    test('a location chosen later brings the weather', () async {
      answerAfter = const Duration(milliseconds: 300);
      addTearDown(() => answerAfter = Duration.zero);
      final c = container(LauncherConfig());
      final held = c.listen(nodesProvider, (_, _) {});
      addTearDown(held.close);
      final card = c.listen(nodeDataProvider('system:weather'), (_, _) {});
      addTearDown(card.close);
      await c.read(nodesProvider.future);
      await c.read(configProvider.notifier).patch({
        'overrides': packOverrides({
          'system': {
            'location': {
              'name': 'Perth',
              'latitude': -31.95,
              'longitude': 115.86,
            },
          },
        }),
      });
      final nodes = await c
          .read(nodesProvider.future)
          .timeout(const Duration(seconds: 5));
      expect(nodes.where((node) => node.id == 'system:weather'), hasLength(1));
    });

    test('the weather waits while no location is given', () async {
      final c = container(LauncherConfig());
      final provider = nodeDataWithProvider((
        id: 'system:weather',
        args: jsonEncode({'unit': 'fahrenheit'}),
      ));
      final held = c.listen(provider, (_, _) {});
      addTearDown(held.close);
      await c.read(configProvider.future);
      await pumpEventQueue();
      expect(c.read(provider), isNull);
    });

    test("the user's own, fixed or asked for", () async {
      final c = container(
        LauncherConfig(
          nodes: [
            _fixed('motto', 'Hi'),
            _asked('lounge', 'http://ha.test/x'),
            _asked('broken', 'http://broken.test'),
          ],
        ),
      );
      expect(await reads(c, '{{motto}} there'), 'Hi there');
      expect(asked, isEmpty);
      expect(
        await reads(c, '{{lounge.state | round:1}}° {{lounge.list[1]}}'),
        '21.5° 2',
      );
      expect(asked.map((source) => source.id), ['lounge']);
      expect(await reads(c, '{{broken.state | default:?}}'), '?');
      // Asked once, not over and over.
      expect(asked.map((source) => source.id), ['lounge', 'broken']);
      expect(await reads(c, '{{unheard.of}}'), '');
    });
  });

  testWidgets('the text, picture and meter widgets show values', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          launcherPlatformProvider.overrideWithValue(
            FakeLauncherPlatform(const [], const []),
          ),
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(
              LauncherConfig(
                nodes: [_fixed('motto', 'Hi'), _fixed('level', '30')],
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Column(
            children: [
              Expanded(
                child: TextVisual(
                  values: {
                    'text': '{{motto}} there',
                    'style': {'color': '#ff0000'},
                  },
                ),
              ),
              Expanded(
                child: PictureVisual(values: {'source': '{{motto.no}}'}),
              ),
              Expanded(
                child: MeterVisual(values: {'value': '{{level}}', 'max': 60}),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text('Hi there'));
    expect(text.style?.color, const Color(0xFFFF0000));
    // No picture to show: the mark of an empty one.
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.byType(MeterVisual), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text too long is cut short, wrapped or moved along', (
    tester,
  ) async {
    const long = 'A very long line of text that will not fit in the box';
    Future<void> show(Map<String, Object?> options) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              height: 60,
              child: TextVisual(
                values: {
                  'style': {'fontSize': 20},
                  ...options,
                },
              ),
            ),
          ),
        ),
      ),
    );
    Text text() => tester.widget<Text>(find.text(long).first);

    await show({'text': long});
    expect(text().overflow, TextOverflow.fade);
    expect(text().maxLines, 1);

    await show({'text': long, 'overflow': 'ellipsis'});
    expect(text().overflow, TextOverflow.ellipsis);

    // 60 high takes two lines of 20 at 1.15, not three.
    await show({'text': long, 'overflow': 'wrap'});
    expect(text().maxLines, 2);

    await show({'text': long, 'overflow': 'scroll'});
    await tester.pump();
    // Twice, so that its start follows its end round.
    expect(find.text(long), findsNWidgets(2));
    final before = tester.getTopLeft(find.text(long).first).dx;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(find.text(long).first).dx, before - 40);

    // What fits stays still, and is there once.
    await show({'text': 'Short', 'overflow': 'scroll'});
    await tester.pump();
    expect(find.byType(Marquee), findsOneWidget);
    expect(find.text('Short'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text takes after the looks around it, but for its own', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => StyleScope.under(
              context,
              // The padding is the box's own, and goes no further.
              const {'color': '#ffd700', 'fontSize': 20, 'padding': 40},
              const Column(
                children: [
                  Expanded(child: TextVisual(values: {'text': 'Plain'})),
                  Expanded(
                    child: TextVisual(
                      values: {
                        'text': 'Own',
                        'style': {'color': '#ff0000', 'fontWeight': 'bold'},
                      },
                    ),
                  ),
                  // A value of a look can be read off anything, like any other.
                  Expanded(
                    child: TemplateScope(
                      values: {'tint': '#00ff00', 'big': 30},
                      child: TextVisual(
                        values: {
                          'text': 'Read',
                          'style': {'color': '{{tint}}', 'fontSize': '{{big}}'},
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    TextStyle of(String text) => tester.widget<Text>(find.text(text)).style!;
    expect(
      (of('Plain').color, of('Plain').fontSize),
      (const Color(0xFFFFD700), 20),
    );
    expect(
      (of('Own').color, of('Own').fontSize, of('Own').fontWeight),
      (const Color(0xFFFF0000), 20, FontWeight.w600),
    );
    expect(
      (of('Read').color, of('Read').fontSize),
      (const Color(0xFF00FF00), 30),
    );
    expect(StyleScope.of(tester.element(find.text('Plain'))), {
      'color': '#ffd700',
      'fontSize': 20,
    });
  });
}
