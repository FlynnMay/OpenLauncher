import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_testing/things.dart';

void main() {
  final all = StateProvider<List<Node>>((ref) => const []);

  Node light(String label, String state) => thing(
    id: 'hub:light/a',
    category: 'light',
    label: label,
    name: 'Lamp',
    data: {'state': state},
  );

  test('the shapes stay put while only values change', () async {
    final container = ProviderContainer(
      overrides: [nodesProvider.overrideWith((ref) async => ref.watch(all))],
    );
    addTearDown(container.dispose);
    container.read(all.notifier).state = [light('Lamp', 'on')];
    final first = await container.read(nodeShapesProvider.future);
    expect(first.single.data, isEmpty);
    expect(first.single.deviceName, 'Lamp');

    container.read(all.notifier).state = [light('Lamp', 'off')];
    expect(await container.read(nodeShapesProvider.future), same(first));

    container.read(all.notifier).state = [light('Desk lamp', 'off')];
    expect(
      (await container.read(nodeShapesProvider.future)).single.name,
      'Desk lamp',
    );
  });
}
