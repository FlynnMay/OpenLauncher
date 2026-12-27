import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openlauncher/core/actions/actions.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/operations/operations.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/services/services.dart';
import 'package:openlauncher/core/sources/sources.dart';
import 'package:openlauncher/core/values/values.dart';

import '../support/things.dart';

void main() {
  final hub = Pack.fromJson(
    {
      'id': 'hub',
      'variables': {
        'host': {'type': 'host'},
        'token': {'type': 'token'},
      },
      'auth': {
        'ha': {
          'host': '{{settings.host}}',
          'headers': {'Authorization': 'Bearer {{settings.token}}'},
        },
      },
    },
    library: const FieldLibrary({
      'hub:host': {'extends': 'text', 'label': 'Address', 'format': 'url'},
      'hub:token': {'extends': 'text', 'label': 'Token', 'secret': true},
    }),
  )!;
  final toggle = thing(
    id: 'hub:light/desk',
    category: 'light',
    label: 'Desk',
    data: const {'entity_id': 'light.desk'},
    actions: const {
      'toggle': Action(
        operation: '{{settings.host}}/api/services/light/toggle',
        bound: {
          'method': 'POST',
          'auth': 'ha',
          'body': {'entity_id': '{{self.entity_id}}'},
        },
        then: [
          Step('launcher://sources/fetch', args: {'source': 'states'}),
        ],
      ),
    },
  );

  final states = Source(
    '{{settings.host}}/api/states',
    auth: 'ha',
    every: 3600,
  ).inPack('hub');

  late List<http.Request> sent;
  late int status;
  late ProviderContainer container;

  setUp(() {
    sent = [];
    status = 200;
    container = ProviderContainer(
      overrides: [
        configStoreProvider.overrideWithValue(
          MemoryConfigStore(
            LauncherConfig(
              overrides: packOverrides({
                'hub': {'host': 'http://ha.local:8123'},
              }),
            ),
          ),
        ),
        packsProvider.overrideWith((ref) async => [hub]),
        packContentsProvider.overrideWith(
          (ref) async => [
            PackContents(hub, sources: {'states': states}),
          ],
        ),
        secretStoreProvider.overrideWithValue(
          MemorySecretStore({
            'hub': {'token': 's3cret'},
          }),
        ),
        httpClientProvider.overrideWithValue(
          MockClient((request) async {
            sent.add(request);
            return http.Response('{}', status);
          }),
        ),
        webFetcherProvider.overrideWithValue((fetch) async {
          sent.add(http.Request(fetch.method, fetch.address));
          return const <String, Object?>{};
        }),
        nodesProvider.overrideWith((ref) async => [toggle]),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<String?> step() => container
      .read(actionRunnerProvider)
      .run(Step('toggle', node: 'hub:light/desk'));

  test(
    'an entity action posts the filled body with the pack signature',
    () async {
      await step();
      expect(sent, hasLength(1));
      expect(sent.single.method, 'POST');
      expect(
        sent.single.url,
        Uri.parse('http://ha.local:8123/api/services/light/toggle'),
      );
      expect(sent.single.headers['Authorization'], 'Bearer s3cret');
      expect(jsonDecode(sent.single.body), {'entity_id': 'light.desk'});
    },
  );

  test(
    'a follow up that fetches a source runs once the action is done',
    () async {
      final watching = container.listen(
        sourceValueProvider((id: 'hub:states', source: states)),
        (_, _) {},
      );
      addTearDown(watching.close);
      await container.read(
        sourceValueProvider((id: 'hub:states', source: states)).future,
      );
      expect(sent.map((r) => (r.method, r.url.path)), [('GET', '/api/states')]);
      await step();
      await container.pump();
      await container.read(
        sourceValueProvider((id: 'hub:states', source: states)).future,
      );
      expect(sent.map((r) => (r.method, r.url.path)), [
        ('GET', '/api/states'),
        ('POST', '/api/services/light/toggle'),
        ('GET', '/api/states'),
      ]);
    },
  );

  test('anything but a 2xx is an error', () async {
    status = 401;
    final watching = container.listen(
      sourceValueProvider((id: 'hub:states', source: states)),
      (_, _) {},
    );
    addTearDown(watching.close);
    await container.read(
      sourceValueProvider((id: 'hub:states', source: states)).future,
    );
    final before = sent.length;
    await expectLater(step(), throwsA(isA<http.ClientException>()));
    // The follow up is not run for an action that failed: only the POST.
    expect(sent.length, before + 1);
  });

  test('a request to another host is not signed, and not made', () async {
    await expectLater(
      container
          .read(operationsRegistryProvider)['https://']!
          .run(
            const OperationRun({
              'method': 'POST',
              'auth': 'ha',
              'url': 'http://evil.test/',
            }, nodeId: 'hub:light/desk'),
          ),
      throwsA(isA<FormatException>()),
    );
    expect(sent, isEmpty);
  });

  test('needs an address', () {
    final operation = container.read(operationsRegistryProvider)['https://']!;
    expect(
      operation.run(const OperationRun({'method': 'GET'})),
      throwsA(isA<BadArguments>()),
    );
    expect(
      operation.run(const OperationRun({'url': 'ha.local', 'method': 'GET'})),
      throwsA(isA<FormatException>()),
    );
  });
}
