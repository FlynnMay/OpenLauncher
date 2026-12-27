import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_testing/host.dart';

void main() {
  test(
    'changes started together all land, none reads a stale config',
    () async {
      final container = ProviderContainer(
        overrides: [
          ...localHost(),
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(LauncherConfig()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(configProvider.future);

      await Future.wait([
        container.setConfig({'wallpaperEvery': 5}),
        container.setConfig({
          'toasts': {'seconds': 9},
        }),
        container.setConfig({
          'overrides': {
            'a': {'name': 'One'},
          },
        }),
      ]);

      final config = await container.read(configProvider.future);
      expect(config.wallpaperEvery, 5);
      expect(config.toasts.seconds, 9);
      expect(config.overrides, {
        'a': {'name': 'One'},
      });
    },
  );
}
