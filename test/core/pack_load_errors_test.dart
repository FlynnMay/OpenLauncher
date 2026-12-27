import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/packs/packs.dart';

void main() {
  ProviderContainer containerOf(Map<String, String> files) {
    final container = ProviderContainer(
      overrides: [
        installedPacksProvider.overrideWith(
          (ref) async => [
            Pack(id: 'hub', name: 'Hub', files: files.keys.toList()),
          ],
        ),
        packReaderProvider.overrideWith(
          (ref) =>
              (pack, path) async =>
                  files[path] == null ? null : utf8.encode(files[path]!),
        ),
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
