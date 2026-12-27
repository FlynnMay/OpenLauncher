import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/sources/sources.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/pack_nodes.dart';
import 'package:openlauncher_engine/kernel/sources/source_rows.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/things.dart';

void main() {
  final rows = StateProvider<List<Object?>>((ref) => const []);
  final generator = Generator.fromJson({
    'from': 'states',
    'node': {
      'id': 'hub:light/{{row.id}}',
      'name': '{{settings.prefix}}{{row.name}}',
    },
  })!;

  ProviderContainer containerWith(Map<String, Object?> settings) {
    final container = ProviderContainer(
      overrides: [
        ...localHost(),
        configStoreProvider.overrideWithValue(
          MemoryConfigStore(
            LauncherConfig(overrides: packOverrides({'hub': settings})),
          ),
        ),
        packsProvider.overrideWith(
          (ref) async => Packs([
            const Pack(id: 'hub', name: 'Hub').copyWith(
              sources: const {'states': Source('https://hub.test/states')},
              generators: {'lights': generator},
            ),
          ]),
        ),
        sourceRowsProvider.overrideWith((ref, at) async => ref.watch(rows)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Map<String, Object?> light(String name) => {'id': 'a', 'name': name};

  test('a poll that changes nothing gives the same list', () async {
    final container = containerWith(const {'prefix': 'My '});
    container.read(rows.notifier).state = [light('Lamp')];
    final first = await container.read(packNodesProvider.future);
    expect(first.single.name, 'My Lamp');

    container.read(rows.notifier).state = [light('Lamp')];
    final second = await container.read(packNodesProvider.future);
    expect(identical(second, first), isTrue);

    container.read(rows.notifier).state = [light('Desk')];
    final third = await container.read(packNodesProvider.future);
    expect(third.single.name, 'My Desk');
  });
}
