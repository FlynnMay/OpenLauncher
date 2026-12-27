import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_testing/host.dart';

void main() {
  ProviderContainer containerOf(Map<String, String> files) {
    final container = ProviderContainer(
      overrides: [
        ...localHost(
          packs: SourcePacks(
            const [Pack(id: 'hub', name: 'Hub')],
            files: {
              for (final MapEntry(:key, :value) in files.entries)
                'hub/$key': value,
            },
          ),
        ),
        configStoreProvider.overrideWithValue(MemoryConfigStore()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'a pack that cannot be read is reported with its file and line',
    () async {
      final container = containerOf({'lights/node.jsonc': '{ "id": '});
      final hub = (await container.read(packsProvider.future)).find('hub')!;
      expect(hub.error, contains('lights/node.jsonc:1'));
      expect(hub.nodes, isEmpty);
    },
  );

  test('a pack that reads has no error', () async {
    final container = containerOf({
      'lights/node.jsonc': '{ "id": "lamp", "name": "Lamp" }',
    });
    final hub = (await container.read(packsProvider.future)).find('hub')!;
    expect(hub.error, isNull);
    expect(hub.nodes, hasLength(1));
  });

  test('a pack is outside its support when written for a newer release', () {
    const pack = Pack(id: 'hub', name: 'Hub', app: '0.3.0');
    expect(pack.supportedBy('0.2.0'), isFalse);
    expect(pack.supportedBy('0.3.0'), isTrue);
  });
}
