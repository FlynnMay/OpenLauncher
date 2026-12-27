import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/access/access.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/media/media_dirs.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/updates/updates.dart';
import 'package:openlauncher/core/values/values.dart';
import 'package:openlauncher/core/wallpaper/wallpaper.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher/server/auth.dart';
import 'package:openlauncher/server/auth_store.dart';
import 'package:openlauncher/server/config_api.dart';
import 'package:openlauncher/server/config_server.dart';
import 'package:openlauncher/server/media_store.dart';
import 'package:openlauncher_domain/packs/pack_node.dart';
import 'package:shelf/shelf.dart';

import '../support/packs.dart';
import '../support/things.dart';
import '../support/updates.dart';

// The smallest valid PNG header is enough: the server only sniffs the type.
final _png = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
]);

Map<String, Object?> _addScreen(String id, {int? basedOn}) => {
  'edits': [
    {
      'address': {'document': true},
      'ops': [
        {'op': 'addScreen', 'id': id, 'screenName': ''},
      ],
    },
  ],
  'basedOn': ?basedOn,
};

Map<String, Object?> _removeScreen(String id) => {
  'edits': [
    {
      'address': {'screen': id},
      'ops': [
        {'op': 'removeScreen'},
      ],
    },
  ],
};

void main() {
  late MemoryConfigStore store;
  late MemorySecretStore secrets;
  late Directory tmp;
  late ProviderContainer container;
  late ConfigApi api;
  late String token;
  final fetched = <Uri>[];

  setUp(() async {
    store = MemoryConfigStore(startingConfig);
    secrets = MemorySecretStore();
    tmp = await Directory.systemTemp.createTemp('openlauncher_test');
    container = ProviderContainer(
      overrides: [
        configStoreProvider.overrideWithValue(store),
        authStoreProvider.overrideWithValue(MemoryAuthStore()),
        secretStoreProvider.overrideWithValue(secrets),
        launcherPlatformProvider.overrideWithValue(
          FakeLauncherPlatform(
            [
              InstalledApp(packageName: 'a', label: 'A', isBanner: false),
              InstalledApp(packageName: 'b', label: 'B', isBanner: false),
            ],
            [TvInput(id: 'tv/HW1', label: 'HDMI 1', type: TvInputType.hdmi)],
          ),
        ),
        mediaDirProvider.overrideWith(
          (ref, use) => Directory('${tmp.path}/${use.folder}'),
        ),
        packsDirProvider.overrideWith((ref) => Directory('${tmp.path}/packs')),
        bundledPacksProvider.overrideWithValue(
          BundledPacks({
            'core': packZip('core'),
            'system': folderZip('system'),
          }),
        ),
        updateSourceProvider.overrideWithValue(
          FakeUpdateSource(release(later)),
        ),
        webFetcherProvider.overrideWithValue((fetch) async {
          if (fetch.address.host == 'broken') throw Exception('No answer');
          if (fetch.address.host == 'rooms.test') {
            fetched.add(fetch.address);
            return {
              'rooms': [
                {'name': 'Lounge', 'floor': 'Up'},
                {'name': 'Study', 'floor': 'Down'},
                {'name': 'Hall'},
              ],
            };
          }
          if (fetch.address.host == 'geocoding-api.open-meteo.com') {
            fetched.add(fetch.address);
            return {
              'results': [
                {
                  'name': 'Perth',
                  'admin1': 'Western Australia',
                  'country': 'Australia',
                  'latitude': -31.95,
                  'longitude': 115.86,
                },
              ],
            };
          }
          return {'state': 'on', 'asked': '${fetch.address}'};
        }),
      ],
    );
    // Listened to, as it is in the app, so it keeps following state changes.
    api = container.listen(configApiProvider, (_, _) {}).read();
    // Pair a device so the tests can reach the API, as a browser would.
    final auth = container.read(authProvider);
    auth.pairing.open();
    token = (await auth.pair(auth.pairing.value!, 'test')).token;
    addTearDown(() async {
      await closePacks(container);
      await tmp.delete(recursive: true);
    });
  });

  // localhost is one of the TV's own addresses, so the host check passes.
  Future<Response> call(String method, String path, {Object? body}) =>
      api.handle(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: {
            'host': 'localhost',
            'cookie': '${Authenticator.cookie}=$token',
            Authenticator.writeHeader: 'test',
            if (body is Map) 'content-type': 'application/json',
          },
          body: body is Map ? jsonEncode(body) : body,
        ),
      );

  Future<Map<String, dynamic>> state() async {
    final response = await call('GET', '/api/state');
    expect(response.statusCode, 200);
    return jsonDecode(await response.readAsString());
  }

  /// What the state says the user gave the variables of [pack].
  Future<Map<String, Object?>> valuesOf(String pack) async => overriddenValues(
    overridesFromJson((await state())['config']['overrides'])[pack],
  );

  /// Uploads [bytes] for [use] and returns the file's id.
  Future<String> upload(Object bytes, {String use = 'picture'}) async {
    final response = await call('POST', '/api/media?as=$use', body: bytes);
    expect(response.statusCode, 200);
    return jsonDecode(await response.readAsString())['id'];
  }

  /// Every uploaded file, as the media manager is told of them.
  Future<List<Map<String, dynamic>>> media() async {
    final response = await call('GET', '/api/media');
    return (jsonDecode(await response.readAsString())['files'] as List).cast();
  }

  /// The apps and inputs the page is told about; the launcher's own
  /// Settings entity is listed too, after them.
  Future<List<Map<String, dynamic>>> nodes() async => [
    for (final Map<String, dynamic> node in (await state())['nodes'])
      // What the device offers: the apps and the inputs.
      if (node['category'] == 'app' || node['category'] == 'input') node,
  ];

  /// The ids of the entities on the TV's home screen, in order.
  Future<List<String>> onTv() async {
    final all = await container.read(nodesProvider.future);
    return [
      for (final item in (await container.read(
        layoutViewProvider.future,
      )).start.root.ownContents)
        if (all.byId(item.handed.firstOrNull) case final node?
            when node.category == appCategory || node.category == inputCategory)
          node.id,
    ];
  }

  test('state lists every entity in display order', () async {
    expect((await nodes()).map((c) => c['id']), [
      'system:input/tv/HW1',
      'system:app/a',
      'system:app/b',
    ]);
    expect((await nodes()).first, {
      'id': 'system:input/tv/HW1',
      'name': 'HDMI 1',
      'modules': {
        // What there is to read of it, its picture as where to fetch it.
        'variables': {
          'input': {'value': 'tv/HW1', 'access': 'public'},
          'icon': {'value': isA<String>(), 'access': 'public'},
          'shape': {'value': 'line', 'access': 'public'},
          'number': {'value': '1', 'access': 'public'},
          'name': {'value': 'HDMI 1', 'access': 'public'},
        },
        // What it defines: the operation each action runs, and with what.
        'actions': {
          'open': {
            'do': 'os://inputs/switch',
            'with': {'input': '{{self.input}}'},
            'label': 'Open',
            'icon': 'material:play_arrow',
          },
        },
      },
      'category': 'input',
      'inbox': true,
    });

    // Inputs get the System pack's line art, served to the page as SVG.
    final icon = _variable((await nodes()).first, 'icon')! as String;
    final response = await call('GET', icon);
    expect(response.headers['content-type'], 'image/svg+xml');
    expect(
      await response.readAsString(),
      File('packs/system/images/input-hdmi.svg').readAsStringSync(),
    );
    expect(_variable((await nodes()).last, 'icon'), isNull);
  });

  test('state offers the layout and what there is to choose from', () async {
    final page = await state();
    // Nothing has been arranged yet, so every entity is in the one section.
    // It sits in the screen's global container.
    final section = page['layout']['screens'][0]['root']['children'].first;
    expect(page['layout']['inbox'], section['id']);
    expect(
      (section['children'] as List).map(
        (i) => i['modules']?['variables']?['source']?['value'],
      ),
      [
        'system:input/tv/HW1',
        'system:app/a',
        'system:app/b',
        'system:settings',
      ],
    );
    // No app on this device offers widgets, so that type is not offered.
    expect((page['visuals'] as List).map((w) => w['module']), [
      'text',
      'picture',
      'icon',
      'meter',
      'preview',
    ]);
    // The quick actions are an instance of the System pack's menu.
    final menu = (page['layout']['screens'][0]['root']['children'] as List)
        .firstWhere((item) => item['id'] == 'quick-actions');
    expect(menu['prefab'], 'system:quick-actions');
    expect(page['ownLayout'], isFalse);
    // The layout is the launcher's, called by address, not an entity.
    expect(
      (page['nodes'] as List).map((node) => node['id']),
      isNot(contains(Layout.homeId)),
    );
    expect(page['config']['toasts'], const ToastOptions().toJson());
    expect(page['access'], {'homeButton': true, 'notifications': true});
  });

  test('the layout is reverted to the System pack\'s', () async {
    List<Object?> ids(Map<String, dynamic> page) => [
      for (final item in page['layout']['screens'][0]['root']['children'])
        item['id'],
    ];
    final start = await state();
    expect(ids(start), ['main', 'quick-actions']);

    // Edited, it is the user's and saved.
    final layout = (start['layout'] as Map).cast<String, Object?>();
    (layout['screens'] as List)[0]['root']['children'].removeLast();
    expect((await call('PUT', '/api/layout', body: layout)).statusCode, 200);
    expect(ids(await state()), ['main']);
    expect((await state())['ownLayout'], isTrue);
    expect(store.config.ownLayout, isTrue);

    // Reverted, it is read from the pack again and not saved.
    expect((await call('DELETE', '/api/layout')).statusCode, 200);
    final reverted = await state();
    expect(ids(reverted), ['main', 'quick-actions']);
    expect(reverted['ownLayout'], isFalse);
    expect(store.config.ownLayout, isFalse);
  });

  test('an action sent by the page is done on the TV', () async {
    final platform =
        container.read(launcherPlatformProvider) as FakeLauncherPlatform;
    Future<Response> step(String what, {String? on, Map? more}) => call(
      'POST',
      '/api/act',
      body: {'do': what, 'node': ?on, 'with': ?more},
    );
    Future<Object?> said(Response response) async {
      expect(response.statusCode, 200);
      return jsonDecode(await response.readAsString())['message'];
    }

    await said(await step('open', on: 'system:app/a'));
    await said(await step('open', on: 'system:input/tv/HW1'));
    expect(platform.launched, ['a', 'tv/HW1']);
    // Settings opens on a screen, and there is none here: nothing is done.
    await said(await step('open', on: 'system:settings'));
    // An improper payload is declined: an entity that is not there, or none
    // named.
    expect((await step('open', on: 'system:app/gone')).statusCode, 400);
    expect((await step('open')).statusCode, 400);
    expect((await step('open', on: '')).statusCode, 400);
    expect(platform.launched, hasLength(2));

    await said(await step('info', on: 'system:app/a'));
    await said(await step('uninstall', on: 'system:app/b'));
    expect(platform.appActions, ['info a', 'uninstall b']);
    // Only apps have these.
    expect((await step('info', on: 'system:input/tv/HW1')).statusCode, 400);

    await said(await step('playPause', on: 'system:media'));
    expect(platform.mediaCommands, [MediaCommand.playPause]);

    // What the TV's settings allow is part of the state.
    platform.access[Access.homeButton] = false;
    container.invalidate(accessProvider);
    expect((await state())['access'], {
      'homeButton': false,
      'notifications': true,
    });
    // The device's actions name it too; no owner is guessed.
    expect((await step('access')).statusCode, 400);
    expect((await step('playPause')).statusCode, 400);
    // The TV shows the screen for it; which permission has to be said.
    final change = {'access': 'homeButton'};
    expect(
      await said(await step('access', on: 'system:device', more: change)),
      isNull,
    );
    expect(platform.accessChanged, [Access.homeButton]);
    expect((await step('access', on: 'system:device')).statusCode, 502);
    platform.noAccessScreen = true;
    expect(
      await said(await step('access', on: 'system:device', more: change)),
      startsWith('This TV has no screen for it\n'),
    );
    await said(await step('tvSettings', on: 'system:device'));
    expect(platform.tvSettingsOpened, 1);

    // What is not the device's doing is done all the same: a variable set.
    await said(
      await call(
        'POST',
        '/api/act',
        body: {
          'do': 'launcher://variables/set',
          'with': {'of': 'lamp', 'var': 'on', 'value': true},
        },
      ),
    );
    expect(
      (await step('set', more: {'of': 'lamp', 'var': 'on'})).statusCode,
      400,
    );

    expect((await step('dance', on: 'system:device')).statusCode, 400);
    expect((await call('POST', '/api/act', body: {})).statusCode, 400);
  });

  test('the page changes the layout by an edit, and undoes it', () async {
    Future<List<String>> screens() async => [
      for (final screen in (await state())['layout']['screens'])
        screen['id'] as String,
    ];
    Future<Map<String, dynamic>> said(Response response, int status) async {
      expect(response.statusCode, status);
      return jsonDecode(await response.readAsString());
    }

    final before = await screens();
    final added = await said(
      await call('POST', '/api/commands', body: _addScreen('x')),
      200,
    );
    expect(added['revision'], 1);
    expect(await screens(), [...before, 'x']);

    await said(await call('POST', '/api/commands/undo', body: {}), 200);
    expect(await screens(), before);
    await said(await call('POST', '/api/commands/redo', body: {}), 200);
    expect(await screens(), [...before, 'x']);

    // What cannot be done is a conflict; what is no edit is a bad request.
    expect(
      (await said(
        await call('POST', '/api/commands', body: _removeScreen('nope')),
        409,
      ))['error'],
      isNotEmpty,
    );
    await said(
      await call('POST', '/api/commands', body: {'type': 'dance'}),
      400,
    );
  });

  test('the page removes a card by an edit, and undoes it exactly', () async {
    Future<Map<String, dynamic>> layout() async => (await state())['layout'];
    final before = await layout();
    final card = Layout.fromJson(before).all
        .firstWhere((node) => node.isInstance);

    final removed = await call(
      'POST',
      '/api/commands',
      body: {
        'edits': [
          {
            'address': {'node': card.id},
            'ops': [
              {'op': 'remove'},
            ],
          },
        ],
      },
    );
    expect(removed.statusCode, 200, reason: await removed.readAsString());
    expect(
      Layout.fromJson(await layout()).node(card.id),
      isNull,
      reason: 'the card is gone',
    );

    expect(
      (await call('POST', '/api/commands/undo', body: {})).statusCode,
      200,
    );
    expect(await layout(), before);

    expect(
      (await call('POST', '/api/commands/redo', body: {})).statusCode,
      200,
    );
    expect(Layout.fromJson(await layout()).node(card.id), isNull);

    final nothing = await call(
      'POST',
      '/api/commands',
      body: {
        'edits': [
          {
            'address': {'node': 'no-such-node'},
            'ops': [
              {'op': 'remove'},
            ],
          },
        ],
      },
    );
    expect(nothing.statusCode, 409);
  });

  test(
    'the page is told of updates, and has the TV check and install',
    () async {
      expect((await state())['update'], containsPair('available', false));
      final checked = await call(
        'POST',
        '/api/act',
        body: {'do': 'check', 'node': 'system:updates'},
      );
      expect(
        jsonDecode(await checked.readAsString())['message'],
        startsWith('Update available'),
      );
      expect((await state())['update'], {
        'current': appVersion,
        'latest': later,
        'available': true,
        'notes': 'Fixes.',
        'status': 'idle',
        'progress': 0,
        'error': null,
      });

      await call(
        'POST',
        '/api/act',
        body: {'do': 'install', 'node': 'system:updates'},
      );
      final platform =
          container.read(launcherPlatformProvider) as FakeLauncherPlatform;
      expect(platform.installed, ['/cache/update.apk']);
      // What is done about them is a setting like any other.
      await call(
        'PUT',
        '/api/config',
        body: {
          'updates': {'mode': 'auto'},
        },
      );
      expect(store.config.updates.mode, UpdateMode.auto);
    },
  );

  test('what is playing is told, with its cover', () async {
    expect((await state())['nowPlaying'], isNull);

    final cover = File('${tmp.path}/art-1.png')..writeAsBytesSync(_png);
    final platform =
        container.read(launcherPlatformProvider) as FakeLauncherPlatform;
    platform.playing = NowPlaying(
      packageName: 'a',
      appLabel: 'A',
      title: 'Song',
      artist: 'Singer',
      artPath: cover.path,
      playing: true,
    );
    platform.notifyNowPlayingChanged();
    await pumpEventQueue();

    final playing = (await state())['nowPlaying'];
    expect(playing, {
      'package': 'a',
      'app': 'A',
      'title': 'Song',
      'artist': 'Singer',
      'playing': true,
      'art': '/api/playing/art?id=art-1.png',
    });
    final art = await call('GET', playing['art']);
    expect(art.statusCode, 200);
    expect(art.headers['content-type'], 'image/png');
    // A cover that has since been replaced is not passed off as the old one.
    expect(
      (await call('GET', '/api/playing/art?id=art-0.png')).statusCode,
      404,
    );
  });

  test('a new layout is saved, repaired and shown on the TV', () async {
    final response = await call(
      'PUT',
      '/api/layout',
      body: {
        'inbox': 'rest',
        'screens': [
          {
            'id': 'home',
            'root': {
              'id': 'home/root',
              'children': [
                {
                  'id': 'top',
                  'name': 'Favourites',
                  'modules': {
                    'layout': {'mode': 'grid', 'columns': 4},
                  },
                  'children': [
                    {
                      'id': 'i1',
                      'prefab': 'system:app-card',
                      'modules': {
                        'variables': {
                          'source': {'value': 'system:app/b', 'type': 'entity'},
                        },
                        'sizing': {'x': 2, 'y': 0, 'w': 9},
                      },
                    },
                    {
                      'id': 'i2',
                      'prefab': 'system:folder-card',
                      'modules': {
                        'variables': {
                          'source': {'value': 'games', 'type': 'entity'},
                        },
                      },
                    },
                    {
                      'id': 'i3',
                      'prefab': 'system:folder-card',
                      'modules': {
                        'variables': {
                          'source': {'value': 'nothing', 'type': 'entity'},
                        },
                      },
                    },
                    {
                      'id': 'i4',
                      'prefab': 'system:weather',
                      'modules': {
                        'variables': {
                          'source': {
                            'value': 'system:weather',
                            'type': 'entity',
                          },
                        },
                      },
                    },
                  ],
                },
                {'id': 'rest'},
                {
                  'id': 'games',
                  'name': 'Games',
                  'modules': {
                    'layout': {'mode': 'flow'},
                    'overlay': {'dock': 'bottom'},
                  },
                  'children': [
                    {
                      'id': 'i5',
                      'prefab': 'system:app-card',
                      'modules': {
                        'variables': {
                          'source': {'value': 'system:app/a', 'type': 'entity'},
                        },
                      },
                    },
                  ],
                },
              ],
            },
          },
        ],
      },
    );
    expect(response.statusCode, 200);

    final saved = store.config.layout;
    final [top, rest, games] = saved.start.root.children;
    expect((top.mode, top.columns), (LayoutMode.grid, 4));
    expect((top.name, saved.inbox), ('Favourites', rest.id));
    // Too wide for the container. A card for a folder that does not exist is
    // kept, but not drawn.
    expect(top.children.map((i) => i.id), ['i1', 'i2', 'i3', 'i4']);
    expect((top.children.first.w, top.children.first.x), (4, 0));
    expect(
      (top.children.last.prefab, top.children.last.handed.firstOrNull),
      ('system:weather', 'system:weather'),
    );
    expect((games.dock, games.hiddenWhenClosed), ('bottom', true));

    // On the TV: app:b on top, app:a inside the folder, and the input,
    // which was placed nowhere, in the container for new entities.
    expect(await onTv(), ['system:app/b', 'system:input/tv/HW1']);
    final view = await container.read(layoutViewProvider.future);
    expect(view.all.map((item) => item.id), isNot(contains('i3')));
    final folder = view.start.root.contents.elementAt(1);
    expect(folder.prefab, folderPrefabId);
    expect(
      view
          .container(folder.handed.firstOrNull!)!
          .contents
          .map((entry) => entry.handed.firstOrNull),
      ['system:app/a'],
    );
    final shown =
        (await state())['layout']['screens'][0]['root']['children'][1];
    expect(
      (shown['children'] as List).map(
        (i) => i['modules']?['variables']?['source']?['value'],
      ),
      ['system:input/tv/HW1', 'system:settings'],
    );
  });

  test('a node\'s picture goes with the node, and its file stays', () async {
    final id = await upload(_png);
    Map<String, Object?> layout(List<Object?> folders) => {
      'screens': [
        {
          'id': 'home',
          'root': {'id': 'home/root', 'children': folders},
        },
      ],
    };
    await call(
      'PUT',
      '/api/layout',
      body: layout([
        {
          'id': 'games',
          'name': 'Games',
          'modules': {
            'layout': {'mode': 'flow'},
            'overlay': {'dock': 'middle'},
            'variables': {
              'icon': {'value': 'host://files/$id'},
            },
          },
        },
      ]),
    );
    expect((await media()).single['used'], isTrue);
    final response = await call('GET', '/api/media/$id');
    expect(response.headers['content-type'], 'image/png');

    await call('PUT', '/api/layout', body: layout([]));
    // Only the media manager deletes files.
    expect(await media(), [
      {'id': id, 'bytes': _png.length, 'used': false},
    ]);
  });

  test('plain settings are set as they are saved', () async {
    var response = await call(
      'PUT',
      '/api/config',
      body: {
        'toasts': {'enabled': false, 'position': 'bottomLeft', 'seconds': 99},
      },
    );
    expect(response.statusCode, 200);
    expect(store.config.toasts.toJson(), {
      'enabled': false,
      'position': 'bottomLeft',
      'seconds': 30,
    });

    // What cannot be read is put right, not refused.
    response = await call('PUT', '/api/config', body: {'toasts': 'loud'});
    expect(response.statusCode, 200);
    expect(store.config.toasts.enabled, isTrue);
    // Files are named by id, never by path.
    response = await call(
      'PUT',
      '/api/config',
      body: {
        'wallpapers': ['/etc/passwd', '../config.json'],
        'overrides': {
          'system:app/a': _pictured('/etc/passwd'),
          'system:app/b': _pictured('host://files/../../etc/passwd'),
        },
      },
    );
    expect(response.statusCode, 200);
    expect(store.config.wallpapers, isEmpty);
    // A picture given as a path is dropped.
    for (final app in ['system:app/a', 'system:app/b']) {
      final node = (await nodes()).firstWhere((c) => c['id'] == app);
      expect(_variable(node, 'icon'), isNull);
    }
    expect((await call('PUT', '/api/config', body: {'v': 1})).statusCode, 400);
  });

  test(
    'the values and the place are settings, and values are asked for',
    () async {
      var response = await call(
        'PUT',
        '/api/config',
        body: {
          'nodes': [
            {
              'id': 'lamp',
              'name': 'Lamp',
              'modules': {
                'source': {
                  'inline': {'url': 'http://ha/x'},
                },
              },
            },
            {
              'id': 'motto',
              'modules': {
                'variables': {
                  'text': {'value': 'Hi', 'access': 'public'},
                },
              },
            },
            {
              'id': 'broken',
              'modules': {
                'source': {
                  'inline': {'from': 'http', 'url': 'http://broken/x'},
                },
              },
            },
          ],
        },
      );
      expect(response.statusCode, 200);
      expect(store.config.nodes.map((node) => node.id), [
        'lamp',
        'motto',
        'broken',
      ]);
      final told = await state();
      expect(told['config']['nodes'][0], {
        'id': 'lamp',
        'name': 'Lamp',
        'modules': {
          'source': {
            'inline': {'url': 'http://ha/x'},
          },
        },
      });
      // They are nodes like the rest.
      expect([
        for (final node in told['nodes']) node['id'],
      ], containsAll(['lamp', 'motto', 'broken']));
      // The three of the user's own are offered like any other widget.
      expect([
        for (final widget in told['visuals']) widget['module'],
      ], containsAll(['text', 'picture', 'meter']));

      Future<(int, Object?)> value(String id) async {
        final response = await call('GET', '/api/fetch?id=$id');
        final said = jsonDecode(await response.readAsString()) as Map;
        return (response.statusCode, said['value']);
      }

      final lamp = await value('lamp');
      expect(lamp.$1, 200);
      expect(lamp.$2, {'state': 'on', 'asked': 'http://ha/x'});
      // Fixed text is the entity's own data; there is nothing to fetch.
      expect((await value('motto')).$1, 404);
      expect((await value('broken')).$1, 502);
      expect((await value('nobody')).$1, 404);

      expect(store.config.nodes, hasLength(3));

      // A value that cannot be kept is left out; the rest are.
      response = await call(
        'PUT',
        '/api/config',
        body: {
          'nodes': [
            {'id': 'self'},
            {'id': 'a'},
            {'id': 'a'},
          ],
        },
      );
      expect(response.statusCode, 200);
      expect(store.config.nodes.map((node) => node.id), ['a']);
    },
  );

  test('a pack source asked with arguments is fetched for the page', () async {
    Future<(int, Object?)> value(String id) async {
      final response = await call(
        'GET',
        '/api/fetch?id=${Uri.encodeQueryComponent(id)}',
      );
      final said = jsonDecode(await response.readAsString()) as Map;
      return (response.statusCode, said['value']);
    }

    const broome =
        '{"location":{"name":"Broome","latitude":-17.96,"longitude":122.2}}';
    final asked = await value('system:weather#$broome');
    expect(asked.$1, 200);
    expect((asked.$2 as Map)['asked'], contains('latitude=-17.96'));
    // Without a location there is nothing to ask; a source that is not there,
    // a pack that is not there and a broken id are no sources either.
    expect((await value('system:weather#{}')).$1, 404);
    expect((await value('system:nowhere#$broome')).$1, 404);
    expect((await value('nopack:weather#$broome')).$1, 404);
    expect((await value('system:weather#{oops')).$1, 404);
  });

  test('looks a location up for the System pack', () async {
    final response = await call(
      'GET',
      '/api/field-options?pack=system&key=location&q=Perth',
    );
    expect(response.statusCode, 200);
    expect(jsonDecode(await response.readAsString()), {
      'options': [
        {
          'title': 'Perth, Western Australia, Australia',
          'group': '',
          'value': {
            'name': 'Perth, Western Australia, Australia',
            'latitude': -31.95,
            'longitude': 115.86,
          },
        },
      ],
    });
    expect(fetched.last.queryParameters['name'], 'Perth');
    expect(
      (await call(
        'GET',
        '/api/field-options?pack=system&key=location&q=',
      )).statusCode,
      400,
    );
    expect(
      (await call(
        'GET',
        '/api/field-options?pack=system&key=unit&q=a',
      )).statusCode,
      400,
    );
  });

  test(
    'options asked for before the setting has a value, from the pack',
    () async {
      await call(
        'POST',
        '/api/packs',
        body: zipOf({
          'pack.json': jsonEncode({
            'id': 'hub',
            'variables': {
              'host': {'type': 'text', 'required': true},
              'rooms': {'type': 'rooms', 'required': true},
            },
          }),
          'rooms/field.json': jsonEncode({
            'extends': 'choice',
            'multiple': true,
            'from': {
              'url': 'http://rooms.test/{{settings.host}}?q={{query}}',
              'rows': 'rooms',
              'label': '{{row.name}}',
              'group': '{{row.floor}}',
              'where': '{{row.name != "Hall"}}',
              'on': 'filter',
            },
          }),
        }),
      );
      await call(
        'PUT',
        '/api/config',
        body: {
          'overrides': packOverrides({
            'hub': {'host': 'main'},
          }),
        },
      );
      final response = await call(
        'GET',
        '/api/field-options?pack=hub&key=rooms&q=',
      );
      expect(response.statusCode, 200);
      expect(jsonDecode(await response.readAsString()), {
        'options': [
          {'title': 'Lounge', 'group': 'Up', 'value': 'Lounge'},
          {'title': 'Study', 'group': 'Down', 'value': 'Study'},
        ],
      });
      expect(fetched.last.path, '/main');
      expect(fetched.last.queryParameters['q'], '');

      // Several kept are a list of single values.
      Future<int> set(Object? rooms) async => (await call(
        'PUT',
        '/api/config',
        body: {
          'overrides': packOverrides({
            'hub': {'host': 'main', 'rooms': rooms},
          }),
        },
      )).statusCode;
      expect(await set(['Lounge', 'Study']), 200);
      expect((await valuesOf('hub'))['rooms'], ['Lounge', 'Study']);
      expect(await set('Lounge'), 400);
      expect(
        await set([
          ['Lounge'],
        ]),
        400,
      );
      // A text setting is no choice from the web.
      expect(
        (await call(
          'GET',
          '/api/field-options?pack=hub&key=host&q=a',
        )).statusCode,
        400,
      );
    },
  );

  test('any type of setting can be a secret', () async {
    await call(
      'POST',
      '/api/packs',
      body: zipOf({
        'pack.json': jsonEncode({
          'id': 'hub',
          'variables': {
            'pin': {'type': 'pin'},
            'beta': {'type': 'beta'},
            'rooms': {'type': 'rooms'},
          },
        }),
        'secrets/field.json': jsonEncode({
          'pin': {'extends': 'number', 'secret': true, 'min': 1000},
          'beta': {'extends': 'toggle', 'secret': true},
          'rooms': {
            'extends': 'choice',
            'secret': true,
            'multiple': true,
            'options': ['a', 'b'],
          },
        }),
      }),
    );
    Future<int> put(String key, Object? value) async => (await call(
      'PUT',
      '/api/secret?pack=hub&key=$key',
      body: {'value': value},
    )).statusCode;
    expect(await put('pin', 1234), 200);
    expect(await put('beta', false), 200);
    expect(await put('rooms', ['a', 'b']), 200);
    // The wrong type, out of range, blank, not an option.
    expect(await put('pin', '1234'), 400);
    expect(await put('pin', 5), 400);
    expect(await put('rooms', []), 400);
    expect(await put('rooms', ['z']), 400);
    expect(
      secrets.load(),
      completion({
        'hub': {'pin': '1234', 'beta': 'false', 'rooms': '["a","b"]'},
      }),
    );
    final told = await state();
    expect(told['secrets']['hub'], unorderedEquals(['pin', 'beta', 'rooms']));
    expect(jsonEncode(told), isNot(contains('1234')));
    // A secret is never a plain setting.
    expect(
      (await call(
        'PUT',
        '/api/config',
        body: {
          'overrides': packOverrides({
            'hub': {'pin': 1234},
          }),
        },
      )).statusCode,
      400,
    );
  });

  test('groups, flat names and premade fields from other packs', () async {
    Future<void> install(
      Map<String, Object?> manifest, [
      Map<String, Object?> fields = const {},
    ]) async {
      final response = await call(
        'POST',
        '/api/packs',
        body: zipOf({
          'pack.json': jsonEncode(manifest),
          for (final MapEntry(:key, :value) in fields.entries)
            '$key/field.json': jsonEncode(value),
        }),
      );
      expect(response.statusCode, 200);
    }

    await install(
      {'id': 'base'},
      {
        'address': {
          'extends': 'group',
          'columns': 4,
          'fields': {
            'street': {'type': 'text', 'span': 2},
            'city': {
              'type': 'choice',
              'from': {
                'url': 'http://rooms.test/x?q={{query}}',
                'rows': 'rooms',
                'label': '{{row.name}}',
                'on': 'filter',
              },
            },
            'postcode': {'type': 'text', 'maxLength': 4},
          },
        },
      },
    );
    await install(
      {
        'id': 'hub',
        'requires': ['base'],
        'variables': {
          'address': {'type': 'home'},
          'login': {'type': 'login'},
          'zip': {'type': 'base:address.postcode'},
        },
      },
      {
        'home': {'extends': 'base:address', 'label': 'Home'},
        'login': {
          'extends': 'group',
          'fields': {
            'user': {'type': 'text'},
            'token': {'type': 'text', 'secret': true},
          },
        },
      },
    );

    // The page is sent every premade field written out.
    final sent = (await state())['packs'].firstWhere((p) => p['id'] == 'hub');
    expect(sent['variableFields'].keys, ['address', 'login', 'zip']);
    expect(sent['variableFields']['address']['label'], 'Home');
    expect(sent['variableFields']['address']['columns'], 4);
    expect(sent['variableFields']['address']['fields'].keys, [
      'street',
      'city',
      'postcode',
    ]);
    expect(
      sent['variableFields']['login']['fields']['token']['secret'],
      isTrue,
    );
    expect(sent['variableFields']['zip']['type'], 'text');

    Future<int> set(Map<String, Object?> settings) async => (await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': packOverrides({'hub': settings}),
      },
    )).statusCode;
    expect(
      await set({
        'address': {'street': 'Main St', 'city': 'Lounge'},
        'login': {'user': 'me'},
        'zip': '6000',
      }),
      200,
    );
    expect((await valuesOf('hub'))['address'], {
      'street': 'Main St',
      'city': 'Lounge',
    });
    // A part that is not there, too long, a secret, a group as a text.
    for (final bad in [
      {
        'address': {'suburb': 'x'},
      },
      {
        'address': {'postcode': '60000'},
      },
      {
        'login': {'token': 'abc'},
      },
      {'address': 'Main St'},
      {
        'zip': {'a': 1},
      },
    ]) {
      expect(await set(bad), 400, reason: '$bad');
    }

    // A secret is reached by its path.
    Future<int> put(String key, Object? value) async => (await call(
      'PUT',
      '/api/secret?pack=hub&key=$key',
      body: {'value': value},
    )).statusCode;
    expect(await put('login.token', 's3cret'), 200);
    expect(await put('login.user', 'me'), 400);
    expect(await put('login', 'x'), 400);
    expect(
      secrets.load(),
      completion({
        'hub': {'login.token': 's3cret'},
      }),
    );
    expect((await state())['secrets']['hub'], ['login.token']);

    // A part of a group asks the web by its path.
    final options = await call(
      'GET',
      '/api/field-options?pack=hub&key=address.city&q=',
    );
    expect(options.statusCode, 200);
    expect((jsonDecode(await options.readAsString()) as Map)['options'], [
      {'title': 'Lounge', 'group': '', 'value': 'Lounge'},
      {'title': 'Study', 'group': '', 'value': 'Study'},
      {'title': 'Hall', 'group': '', 'value': 'Hall'},
    ]);
    expect(
      (await call(
        'GET',
        '/api/field-options?pack=hub&key=address&q=',
      )).statusCode,
      400,
    );
  });

  test('entities left out of the layout are removed, not put back', () async {
    final page = await state();
    final layout = page['layout'] as Map<String, dynamic>;
    final section = layout['screens'][0]['root']['children'][0];
    // What the page does to remove an entity: drop its item and say so.
    (section['children'] as List).removeWhere(
      (i) =>
          i['modules']?['variables']?['source']?['value'] ==
          'system:input/tv/HW1',
    );
    layout['removed'] = ['system:input/tv/HW1'];
    expect((await call('PUT', '/api/layout', body: layout)).statusCode, 200);

    expect(await onTv(), ['system:app/a', 'system:app/b']);
    final after = await state();
    expect(after['layout']['removed'], ['system:input/tv/HW1']);
    // Still offered, so it can be added again.
    expect(
      (after['nodes'] as List).map((c) => c['id']),
      contains('system:input/tv/HW1'),
    );

    // Adding it again, twice: an entity can be in more than one place.
    final again = after['layout'] as Map<String, dynamic>;
    (again['screens'][0]['root']['children'][0]['children'] as List).addAll([
      for (final id in ['x1', 'x2'])
        {
          'id': id,
          'prefab': 'system:app-card',
          'modules': {
            'variables': {
              'source': {'value': 'system:input/tv/HW1', 'type': 'entity'},
            },
          },
        },
    ]);
    await call('PUT', '/api/layout', body: again);
    expect(await onTv(), [
      'system:app/a',
      'system:app/b',
      'system:input/tv/HW1',
      'system:input/tv/HW1',
    ]);
    expect(store.config.layout.removed, isEmpty);
  });

  test('an uploaded picture is used once the config points at it', () async {
    final id = await upload(_png);
    expect(store.config.pictureFiles, isEmpty);
    expect((await media()).single['used'], isFalse);
    Future<Response> iconOf(String app) async {
      final node = (await nodes()).firstWhere((c) => c['id'] == app);
      return call('GET', _variable(node, 'icon')! as String);
    }

    var response = await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': {'system:app/a': _pictured('host://files/$id')},
      },
    );
    expect(response.statusCode, 200);
    final node = (await nodes()).firstWhere((c) => c['id'] == 'system:app/a');
    expect(_variable(node, 'shape'), 'banner');
    response = await iconOf('system:app/a');
    expect(response.headers['content-type'], 'image/png');
    expect(await response.read().expand((b) => b).toList(), _png);
    expect((await state())['config']['overrides'], {
      'system:app/a': _pictured('host://files/$id'),
    });
    expect((await media()).single['used'], isTrue);

    // A file in use is not deleted.
    expect((await call('DELETE', '/api/media?id=$id')).statusCode, 409);

    // A second picture leaves the first on the TV, unused.
    final second = await upload(_png);
    await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': {'system:app/a': _pictured('host://files/$second')},
      },
    );
    expect(
      {for (final file in await media()) file['id']: file['used']},
      {id: false, second: true},
    );

    // Deleting the unused takes only those.
    response = await call('DELETE', '/api/media');
    expect(jsonDecode(await response.readAsString()), {'deleted': 1});
    expect((await media()).single['id'], second);
    expect((await call('DELETE', '/api/media?id=$id')).statusCode, 404);

    // An id with no file points at nothing.
    await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': {'system:app/a': _pictured('host://files/$id')},
      },
    );
    expect((await iconOf('system:app/a')).statusCode, 404);
  });

  test('a node is renamed and given another node\'s picture', () async {
    Future<Map<String, dynamic>> node(String id) async =>
        (await nodes()).firstWhere((c) => c['id'] == id);
    final borrowing = {
      'modules': {
        'variables': {
          for (final key in const ['icon', 'shape'])
            key: {'value': "{{system:'input/tv/HW1'.$key}}"},
        },
      },
    };

    var response = await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': {
          'system:app/a': {'name': 'Films', ...borrowing},
        },
      },
    );
    expect(response.statusCode, 200);
    var a = await node('system:app/a');
    expect(a['name'], 'Films');
    response = await call('GET', _variable(a, 'icon')! as String);
    expect(response.headers['content-type'], 'image/svg+xml');
    expect((await state())['config']['overrides'], {
      'system:app/a': {'name': 'Films', ...borrowing},
    });

    // Without the name, the pack's comes back; the picture stays.
    await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': {'system:app/a': borrowing},
      },
    );
    a = await node('system:app/a');
    expect(a['name'], 'A');
    response = await call('GET', _variable(a, 'icon')! as String);
    expect(response.headers['content-type'], 'image/svg+xml');

    response = await call(
      'PUT',
      '/api/config',
      body: {
        'overrides': {
          'system:app/a': {'name': 'x' * 61},
        },
      },
    );
    expect(response.statusCode, 400);
  });

  group('wallpaper', () {
    // Just enough of an MP4 for the type to be recognised.
    final mp4 = Uint8List.fromList([
      0,
      0,
      0,
      24,
      ...ascii.encode('ftypisom'),
      ...List.filled(40, 7),
    ]);

    Future<List<String>> wallpapers() async =>
        ((await state())['config']['wallpapers'] as List).cast();

    test(
      'an uploaded video is the wallpaper once the config lists it',
      () async {
        expect(await wallpapers(), isEmpty);

        final id = await upload(mp4, use: 'wallpaper');
        expect(id, endsWith('.mp4'));
        expect(store.config.wallpaper, isNull);
        var response = await call(
          'PUT',
          '/api/config',
          body: {
            'wallpapers': [id],
          },
        );
        expect(response.statusCode, 200);
        expect(await wallpapers(), [id]);
        final saved = File(store.config.wallpaper!);
        expect(saved.readAsBytesSync(), mp4);
        expect(
          container.read(wallpaperProvider),
          Wallpaper(saved.path, WallpaperType.video),
        );

        response = await call('GET', '/api/media/$id');
        expect(response.statusCode, 200);
        expect(response.headers['content-type'], 'video/mp4');
        expect(response.headers['content-length'], '${mp4.length}');

        // Off the list, its file stays until it is deleted as media.
        await call('PUT', '/api/config', body: {'wallpapers': []});
        expect(store.config.wallpaper, isNull);
        expect(saved.existsSync(), isTrue);
        expect((await call('DELETE', '/api/media?id=$id')).statusCode, 200);
        expect(saved.existsSync(), isFalse);
      },
    );

    test('several wallpapers are kept in the order given, and timed', () async {
      final video = await upload(mp4, use: 'wallpaper');
      final picture = await upload(_png, use: 'wallpaper');
      await call(
        'PUT',
        '/api/config',
        body: {
          'wallpapers': [video, picture],
          'wallpaperEvery': 15,
        },
      );
      // The first is the one shown.
      expect(container.read(wallpaperProvider)?.type, WallpaperType.video);
      expect(store.config.wallpaperEvery, 15);
      expect((await state())['config']['wallpaperEvery'], 15);

      await call(
        'PUT',
        '/api/config',
        body: {
          'wallpapers': [picture, video, 'nothing.png'],
        },
      );
      expect(await wallpapers(), [picture, video]);
      expect(store.config.wallpaperEvery, 15);

      await call(
        'PUT',
        '/api/config',
        body: {'wallpapers': List.filled(20, picture)},
      );
      expect(store.config.wallpapers, hasLength(LauncherConfig.maxWallpapers));
    });

    test('serves byte ranges for video playback', () async {
      final id = await upload(mp4, use: 'wallpaper');
      Future<Response> range(String value) => api.handle(
        Request(
          'GET',
          Uri.parse('http://localhost/api/media/$id'),
          headers: {
            'host': 'localhost',
            'range': value,
            'cookie': '${Authenticator.cookie}=$token',
          },
        ),
      );
      Future<List<int>> bytes(Response r) => r.read().expand((b) => b).toList();

      var response = await range('bytes=4-11');
      expect(response.statusCode, 206);
      expect(response.headers['content-range'], 'bytes 4-11/${mp4.length}');
      expect(await bytes(response), mp4.sublist(4, 12));

      response = await range('bytes=50-');
      expect(await bytes(response), mp4.sublist(50));

      response = await range('bytes=-5');
      expect(await bytes(response), mp4.sublist(mp4.length - 5));

      // Past the end there is nothing to send. (Asked with no end, as
      // `bytes=999-`, shelf_static sends the whole file instead.)
      expect((await range('bytes=999-1200')).statusCode, 416);
    });

    test('rejects files that are not pictures or videos', () async {
      var response = await call(
        'POST',
        '/api/media?as=wallpaper',
        body: utf8.encode('just some text'),
      );
      expect(response.statusCode, 415);
      // A video is not a picture.
      response = await call('POST', '/api/media?as=picture', body: mp4);
      expect(response.statusCode, 415);
      expect((await call('POST', '/api/media', body: _png)).statusCode, 400);
      expect(await media(), isEmpty);
      expect(Directory('${tmp.path}/wallpaper').listSync(), isEmpty);
      expect((await call('GET', '/api/media/nothing.png')).statusCode, 404);
    });

    test('recognises WebM and Matroska', () {
      Uint8List ebml(String docType) => Uint8List.fromList([
        0x1A,
        0x45,
        0xDF,
        0xA3,
        0x9F,
        0x42,
        0x82,
        0x84,
        ...ascii.encode(docType),
        ...List.filled(20, 0),
      ]);
      expect(sniffVideoExtension(ebml('webm')), 'webm');
      expect(sniffVideoExtension(ebml('matroska')), 'mkv');
      expect(sniffVideoExtension(_png), isNull);
    });
  });

  test('rejects bad requests', () async {
    Future<int> status(String method, String path, {Object? body}) async =>
        (await call(method, path, body: body)).statusCode;

    expect(await status('GET', '/nope'), 404);
    expect(await status('PUT', '/api/hidden?id=app:a', body: {}), 404);
    expect(await status('GET', '/api/icon?id=app:zzz'), 404);
    expect(await status('PUT', '/api/layout', body: 'not json'), 400);
    expect(
      await status(
        'PUT',
        '/api/layout',
        body: {
          'screens': [1],
        },
      ),
      400,
    );
    expect(
      await status('POST', '/api/media?as=picture', body: utf8.encode('hello')),
      415,
    );
  });

  test('packs are listed, served, installed and removed', () async {
    Future<List<Object?>> packs() async => [
      for (final Map pack in (await state())['packs']) pack['id'],
    ];
    expect(await packs(), ['core', 'system']);
    expect((await state())['packs'].first, {
      'id': 'core',
      'name': 'Pack core',
      'version': '1',
      'author': '',
      'licence': '',
      'source': '',
      'requires': <Object?>[],
      'categories': <String, Object?>{},
      'builtIn': true,
      'bytes': isPositive,
      'files': ['fonts/core.ttf', 'icons/core.json'],
    });

    // A pack's files are read by the editor from the TV.
    var response = await call('GET', '/api/packs/core/icons/core.json');
    expect(response.statusCode, 200);
    expect(response.headers['cache-control'], 'no-cache');
    expect(jsonDecode(await response.readAsString())['font'], 'core.ttf');
    response = await call('GET', '/api/packs/core/fonts/core.ttf');
    expect(await response.read().expand((chunk) => chunk).toList(), fontBytes);
    for (final path in [
      '/api/packs/core/icons/none.json',
      '/api/packs/none/pack.json',
      '/api/packs/core',
      '/api/packs/core/%2e%2e/%2e%2e/config.json',
    ]) {
      expect((await call('GET', path)).statusCode, 404, reason: path);
    }

    response = await call('POST', '/api/packs', body: packZip('mdi'));
    expect(response.statusCode, 200);
    expect(jsonDecode(await response.readAsString()), {'id': 'mdi'});
    // By name: a built-in pack is listed like any other.
    expect(await packs(), ['core', 'mdi', 'system']);

    response = await call('POST', '/api/packs', body: [1, 2, 3]);
    expect(response.statusCode, 415);
    expect(jsonDecode(await response.readAsString()), {
      'error': 'Not a zip file',
    });

    expect((await call('DELETE', '/api/packs')).statusCode, 400);
    expect((await call('DELETE', '/api/packs?id=none')).statusCode, 404);
    expect((await call('DELETE', '/api/packs?id=core')).statusCode, 409);
    expect((await call('DELETE', '/api/packs?id=system')).statusCode, 409);
    expect((await call('DELETE', '/api/packs?id=mdi')).statusCode, 200);
    expect(await packs(), ['core', 'system']);
  });

  test('a pack\'s settings are set, and its secret is kept apart', () async {
    final response = await call(
      'POST',
      '/api/packs',
      body: zipOf({
        'pack.json': jsonEncode({
          'id': 'hub',
          'variables': {
            'host': {'type': 'host', 'required': true},
            'room': {'type': 'room'},
            'token': {'type': 'token'},
            'bad name': {'type': 'text'},
            'odd': {'type': 'nothing'},
          },
        }),
        'hub/field.json': jsonEncode({
          'host': {'extends': 'text', 'label': 'Address', 'format': 'url'},
          'room': {
            'extends': 'choice',
            'options': {'a': 'Lounge', 'b': 'Study'},
          },
          'token': {'extends': 'text', 'label': 'Access token', 'secret': true},
        }),
      }),
    );
    expect(response.statusCode, 200);
    final pack = (await state())['packs'].firstWhere((p) => p['id'] == 'hub');
    expect(pack['variableFields'], {
      'host': {
        'label': 'Address',
        'type': 'text',
        'format': 'url',
        'required': true,
      },
      'room': {
        'type': 'choice',
        'options': {'a': 'Lounge', 'b': 'Study'},
      },
      'token': {'label': 'Access token', 'type': 'text', 'secret': true},
    });

    Future<int> set(Map<String, Map<String, Object?>> settings) async =>
        (await call(
          'PUT',
          '/api/config',
          body: {'overrides': packOverrides(settings)},
        )).statusCode;
    expect(
      await set({
        'hub': {'host': 'http://ha.local:8123', 'room': 'b'},
      }),
      200,
    );
    expect(await valuesOf('hub'), {
      'host': 'http://ha.local:8123',
      'room': 'b',
    });
    // Not a url, not a choice, not a setting, a secret, not a pack.
    for (final bad in [
      {
        'hub': {'host': 'ha.local'},
      },
      {
        'hub': {'room': 'c'},
      },
      {
        'hub': {'nope': 1},
      },
      {
        'hub': {'token': 'abc'},
      },
      {
        'other': {'host': 'http://x'},
      },
    ]) {
      expect(await set(bad), 400, reason: '$bad');
    }

    Future<Response> secret(String method, String key, [Object? body]) =>
        call(method, '/api/secret?pack=hub&key=$key', body: body);
    expect((await secret('PUT', 'token', {'value': 's3cret'})).statusCode, 200);
    expect(
      secrets.load(),
      completion({
        'hub': {'token': 's3cret'},
      }),
    );
    // Only that it is set goes to the page, anywhere in the state.
    final told = await state();
    expect(told['secrets'], {
      'hub': ['token'],
    });
    expect(jsonEncode(told), isNot(contains('s3cret')));
    expect(jsonEncode(store.config.toJson()), isNot(contains('s3cret')));
    expect((await secret('PUT', 'host', {'value': 'x'})).statusCode, 400);
    expect((await secret('PUT', 'token', {'value': 1})).statusCode, 400);
    // Blank or missing never clears it; only a delete does.
    expect((await secret('PUT', 'token', {'value': ''})).statusCode, 400);
    expect((await secret('PUT', 'token', {})).statusCode, 400);
    expect(
      secrets.load(),
      completion({
        'hub': {'token': 's3cret'},
      }),
    );

    expect((await secret('DELETE', 'token')).statusCode, 200);
    expect((await state())['secrets'], isEmpty);
    await secret('PUT', 'token', {'value': 'again'});
    expect((await call('DELETE', '/api/packs?id=hub')).statusCode, 200);
    expect(secrets.load(), completion(isEmpty));
  });

  test('a pack\'s settings are checked on every way in', () async {
    await call(
      'POST',
      '/api/packs',
      body: zipOf({
        'pack.json': jsonEncode({
          'id': 'hub',
          'variables': {
            'host': {'type': 'host'},
          },
        }),
        'hub/field.json': jsonEncode({
          'host': {'extends': 'text', 'format': 'url'},
        }),
      }),
    );
    Map<String, Object?> setting(Map<String, Map<String, Object?>> value) => {
      'edits': [
        {
          'address': {'document': true},
          'ops': [
            {
              'op': 'setSetting',
              'key': 'overrides',
              'value': packOverrides(value),
            },
          ],
        },
      ],
    };
    final bad = await call(
      'POST',
      '/api/commands',
      body: setting({
        'hub': {'host': 'not a url'},
      }),
    );
    expect(bad.statusCode, 400);
    final ghost = await call(
      'POST',
      '/api/commands',
      body: setting({
        'nobody': {'host': 'http://x.test'},
      }),
    );
    expect(ghost.statusCode, 400);
    final good = await call(
      'POST',
      '/api/commands',
      body: setting({
        'hub': {'host': 'http://ha.local:8123'},
      }),
    );
    expect(good.statusCode, 200);
  });

  test('checking a pack says what installing it would do', () async {
    Future<Map<String, dynamic>> check(String version) async {
      final response = await call(
        'POST',
        '/api/packs?check=true',
        body: zipOf({
          'pack.json': jsonEncode({'id': 'hub', 'version': version}),
        }),
      );
      expect(response.statusCode, 200);
      return jsonDecode(await response.readAsString());
    }

    expect((await check('1.0'))['change'], 'new');
    expect(
      (await call(
        'POST',
        '/api/packs',
        body: zipOf({
          'pack.json': jsonEncode({'id': 'hub', 'version': '1.0'}),
        }),
      )).statusCode,
      200,
    );
    expect((await check('1.0'))['change'], 'same');
    expect((await check('1.2'))['change'], 'newer');
    expect((await check('0.9'))['change'], 'older');
    expect((await check('beta'))['change'], 'different');
    expect((await check('1.2'))['installedVersion'], '1.0');
    final packs = ((await state())['packs'] as List).map((p) => p['id']);
    expect(packs, contains('hub'));
    expect(
      ((await state())['packs'] as List).firstWhere(
        (p) => p['id'] == 'hub',
      )['version'],
      '1.0',
    );
  });

  test('event stream sends the state now and after each change', () async {
    final response = await call('GET', '/api/events');
    expect(response.headers['content-type'], 'text/event-stream');
    final events = <Map<String, dynamic>>[];
    var named = false;
    final sub = response.read().transform(utf8.decoder).listen((chunk) {
      for (final line in const LineSplitter().convert(chunk)) {
        if (line.startsWith('event: ')) named = true;
        if (line.isEmpty) named = false;
        // Named events are not states.
        if (line.startsWith('data: ') && !named) {
          events.add(jsonDecode(line.substring(6)));
        }
      }
    });
    addTearDown(sub.cancel);

    await nodes();
    await pumpEventQueue();
    expect(events, hasLength(1));

    await call(
      'PUT',
      '/api/config',
      body: {
        'toasts': {'seconds': 9},
      },
    );
    await pumpEventQueue();
    expect(events, hasLength(2));
    expect(events.last['config']['toasts']['seconds'], 9);
  });

  test('event stream tells of each edit as a named event', () async {
    final response = await call('GET', '/api/events');
    final text = StringBuffer();
    final sub = response.read().transform(utf8.decoder).listen(text.write);
    addTearDown(sub.cancel);
    await nodes();
    await pumpEventQueue();

    await call('POST', '/api/commands', body: _addScreen('seen'));
    await pumpEventQueue();

    final blocks = text.toString().split('\n\n');
    final event = blocks.singleWhere((b) => b.startsWith('event: edit'));
    final entry = jsonDecode(event.split('\n').last.substring(6)) as Map;
    expect(entry['revision'], 1);
    expect(entry['cause'], 'run');
    expect(entry['edit'], contains('edits'));
    // Plain events are still only states.
    expect(
      blocks
          .where((b) => b.startsWith('data: '))
          .every(
            (b) =>
                jsonDecode(b.substring(6)) is Map &&
                (jsonDecode(b.substring(6)) as Map).containsKey('layout'),
          ),
      isTrue,
    );
  });

  test('a new event stream starts with how far the edits have got', () async {
    await call('POST', '/api/commands', body: _addScreen('q'));
    final response = await call('GET', '/api/events');
    final text = StringBuffer();
    final sub = response.read().transform(utf8.decoder).listen(text.write);
    addTearDown(sub.cancel);
    await nodes();
    await pumpEventQueue();
    expect(
      text.toString(),
      startsWith('event: revision\ndata: {"revision":1}'),
    );
  });

  test('a view only the same device has changed since is not stale', () async {
    Future<Response> add(String id, {int? basedOn}) =>
        call('POST', '/api/commands', body: _addScreen(id, basedOn: basedOn));
    expect((await add('one')).statusCode, 200);
    // The same device looking at an older layout is fine: it did the change.
    expect((await add('two', basedOn: 0)).statusCode, 200);
    expect((await add('three', basedOn: 2)).statusCode, 200);
  });

  test('the edits done after a revision can be asked for', () async {
    Future<Map<String, dynamic>> after(int revision) async => jsonDecode(
      await (await call(
        'GET',
        '/api/commands/log?after=$revision',
      )).readAsString(),
    );
    for (final id in ['a', 'b']) {
      await call('POST', '/api/commands', body: _addScreen(id));
    }
    await call('POST', '/api/commands/undo', body: {});

    final entries = (await after(1))['entries'] as List;
    expect([for (final e in entries) e['revision']], [2, 3]);
    expect([for (final e in entries) e['cause']], ['run', 'undo']);
    expect((await call('GET', '/api/commands/log')).statusCode, 400);
  });

  test('the real server answers over HTTP', () async {
    final server = (await container.read(configServerProvider.future))!;
    final client = HttpClient();
    addTearDown(client.close);
    final request = await client.get('127.0.0.1', server.port, '/api/state');
    request.headers.set('cookie', '${Authenticator.cookie}=$token');
    final response = await request.close();
    expect(response.statusCode, 200);
    final state = jsonDecode(await response.transform(utf8.decoder).join());
    // An input, two apps, the launcher's settings, and those there is one
    // of: the clock, the media player, the device and updates. The weather
    // waits for a place.
    expect(state['nodes'], hasLength(8));
  });

  test('a forwarded host does not pass the host check', () async {
    final server = (await container.read(configServerProvider.future))!;
    final client = HttpClient();
    addTearDown(client.close);
    final request = await client.get('127.0.0.1', server.port, '/api/state');
    request.headers
      ..host = 'attacker.example'
      ..set('x-forwarded-host', 'localhost')
      ..set('cookie', '${Authenticator.cookie}=$token');
    final response = await request.close();
    await response.drain<void>();
    expect(response.statusCode, 403);
  });

  group('pairing', () {
    final session = '${Authenticator.cookie}=';

    // A request without the shared [call]'s session or host.
    Future<Response> raw(
      String method,
      String path, {
      String host = 'localhost',
      Map<String, String> headers = const {},
      Object? body,
    }) => api.handle(
      Request(
        method,
        Uri.parse('http://$host$path'),
        headers: {'host': host, ...headers},
        body: body,
      ),
    );

    Future<Response> pair(String code) => raw(
      'POST',
      '/api/pair',
      headers: {
        Authenticator.writeHeader: 'test',
        'content-type': 'application/json',
      },
      body: jsonEncode({'code': code, 'label': 'phone'}),
    );

    test(
      'the API refuses a request with no session, and clears a bad one',
      () async {
        expect((await raw('GET', '/api/state')).statusCode, 401);
        final bad = await raw(
          'GET',
          '/api/state',
          headers: {'cookie': '${session}not-a-real-token'},
        );
        expect(bad.statusCode, 401);
        expect(bad.headers['set-cookie'], contains('Max-Age=0'));
      },
    );

    test('the API refuses a request to another host', () async {
      final response = await raw(
        'GET',
        '/api/state',
        host: 'attacker.example',
        headers: {'cookie': '$session$token'},
      );
      expect(response.statusCode, 403);
    });

    test('a token in the query is not accepted', () async {
      final response = await raw(
        'GET',
        '/api/state?t=${Uri.encodeQueryComponent(token)}',
      );
      expect(response.statusCode, 401);
    });

    test('the editor page itself loads without a session', () async {
      // Not served in tests (no bundle), but the guard must let it through
      // rather than answer 401/403.
      final status = (await raw('GET', '/')).statusCode;
      expect(status, isNot(401));
      expect(status, isNot(403));
    });

    test('a write without the editor header is refused', () async {
      final response = await raw(
        'PUT',
        '/api/config',
        headers: {
          'cookie': '$session$token',
          'content-type': 'application/json',
        },
        body: jsonEncode({'overrides': <String, Object?>{}}),
      );
      expect(response.statusCode, 403);
    });

    test('a write from another origin is refused', () async {
      final response = await raw(
        'PUT',
        '/api/config',
        headers: {
          'cookie': '$session$token',
          Authenticator.writeHeader: 'test',
          'origin': 'http://attacker.example',
          'content-type': 'application/json',
        },
        body: jsonEncode({'overrides': <String, Object?>{}}),
      );
      expect(response.statusCode, 403);
    });

    test('a write from the TV\'s own page is let through', () async {
      final response = await raw(
        'PUT',
        '/api/config',
        headers: {
          'cookie': '$session$token',
          Authenticator.writeHeader: 'test',
          'origin': 'http://localhost',
          'content-type': 'application/json',
        },
        body: jsonEncode({'overrides': <String, Object?>{}}),
      );
      expect(response.statusCode, 200);
    });

    test('a large pairing request is refused unread', () async {
      final response = await raw(
        'POST',
        '/api/pair',
        headers: {Authenticator.writeHeader: 'test'},
        body: Stream.value(List.filled(64 * 1024, 32)),
      );
      expect(response.statusCode, 413);
    });

    test('a long name is refused without using up the code', () async {
      final code = container.read(authProvider).pairing.value!;
      final long = await raw(
        'POST',
        '/api/pair',
        headers: {Authenticator.writeHeader: 'test'},
        body: jsonEncode({'code': code, 'label': 'x' * 61}),
      );
      expect(long.statusCode, 400);
      expect((await pair(code)).statusCode, 200);
    });

    test('the wrong code is refused', () async {
      expect((await pair('nope')).statusCode, 403);
    });

    test('pairing is refused while the TV is not showing a code', () async {
      final pairing = container.read(authProvider).pairing;
      final code = pairing.value!;
      pairing.close();
      final response = await pair(code);
      expect(response.statusCode, 403);
      expect(await response.readAsString(), contains('closed'));
    });

    test('too many wrong codes lock pairing, even for the right one', () async {
      final pairing = container.read(authProvider).pairing;
      for (var i = 0; i < 5; i++) {
        expect((await pair('nope')).statusCode, 403);
      }
      final locked = await pair(pairing.value!);
      expect(locked.statusCode, 429);
      expect(int.parse(locked.headers['retry-after']!), greaterThan(0));
    });

    test('the right code sets a usable session cookie', () async {
      final paired = await pair(container.read(authProvider).pairing.value!);
      expect(paired.statusCode, 200);
      final cookie = paired.headers['set-cookie']!;
      expect(cookie, contains('HttpOnly'));
      expect(cookie, contains('SameSite=Strict'));
      // The token is in the cookie only, out of reach of the page's scripts.
      expect(await paired.readAsString(), isNot(contains('token')));
      final used = await raw(
        'GET',
        '/api/state',
        headers: {'cookie': cookie.split(';').first},
      );
      expect(used.statusCode, 200);
    });

    test('a device can be listed and revoked', () async {
      final listed =
          jsonDecode(
                await (await call('GET', '/api/devices')).readAsString(),
              )['devices']
              as List;
      expect(listed, hasLength(1));
      expect(listed.first['label'], 'test');

      await call('DELETE', '/api/devices?id=${listed.first['id']}');
      // The session that was revoked no longer works.
      expect((await call('GET', '/api/state')).statusCode, 401);
    });

    test('revoking a device ends its open event stream', () async {
      final events = await call('GET', '/api/events');
      expect(events.statusCode, 200);
      var ended = false;
      final reading = events.read().listen(null, onDone: () => ended = true);
      addTearDown(reading.cancel);
      await pumpEventQueue();
      expect(ended, isFalse);

      final id = (await container.read(authProvider).devices()).first['id'];
      await container.read(authProvider).revoke(id! as String);
      await pumpEventQueue();
      expect(ended, isTrue);
    });
  });
}

/// The value of the variable [name] of a node the page was sent.
Object? _variable(Map<Object?, Object?> node, String name) => switch (node) {
  {'modules': {'variables': final Map<Object?, Object?> variables}} =>
    switch (variables[name]) {
      {'value': final value} => value,
      _ => null,
    },
  _ => null,
};

Map<String, Object?> _pictured(String file) => {
  'modules': {
    'variables': {
      'icon': {'value': file},
      'shape': {'value': 'banner'},
    },
  },
};
