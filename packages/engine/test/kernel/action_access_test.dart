import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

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
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        ...launcherOverridesWith(
          areas: [
            _saying(['say']),
          ],
        ),
        configStoreProvider.overrideWithValue(
          MemoryConfigStore(
            LauncherConfig(
              nodes: [
                thing(
                  id: 'desk',
                  category: 'lamp',
                  label: 'Desk',
                  actions: {
                    'wave': Action(operation: 'launcher://test/say'),
                    'tidy': Action(
                      operation: 'launcher://test/say',
                      access: NodeAccess.protected,
                    ),
                    'hide': Action(
                      operation: 'launcher://test/say',
                      access: NodeAccess.private,
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
        capabilitiesProvider.overrideWithValue(
          FakeDevice(const [], const []).capabilities,
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<String?> run(String name, {String? from}) => container
      .read(actionRunnerProvider)
      .run(Step(name, node: 'desk'), component: from);

  test('a public action can be told to run by anyone', () async {
    expect(await run('wave'), 'said');
    expect(await run('wave', from: 'other'), 'said');
  });

  test('a protected one is for the node and what is under it', () async {
    expect(run('tidy'), throwsA(isA<ImproperStep>()));
    expect(run('tidy', from: 'other'), throwsA(isA<ImproperStep>()));
    expect(await run('tidy', from: 'desk'), 'said');
    expect(await run('tidy', from: 'desk/icon'), 'said');
  });

  test('a private one is for the node alone', () async {
    expect(run('hide', from: 'desk/icon'), throwsA(isA<ImproperStep>()));
    expect(await run('hide', from: 'desk'), 'said');
  });
}
