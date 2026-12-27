import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/areas/screens/screen_tree.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';

void main() {
  test(
    'the editor works on the screen shown, and keeps the startup screen',
    () async {
      final c = ProviderContainer(
        overrides: [
          ...launcherOverrides,
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
          ),
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(
              LauncherConfig(
                layout: Layout(
                  inbox: '',
                  screens: [Screen.empty('a'), Screen.empty('b')],
                  startup: const Startup('a'),
                ).normalised(),
              ),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(currentScreenProvider, (_, _) {});
      await c.read(layoutViewProvider.future);
      c.listen(editedLayoutProvider, (_, _) {});
      expect(c.read(editedLayoutProvider)?.start.id, 'a');
      c.read(shownScreensProvider.notifier).open('b');
      final edited = c.read(editedLayoutProvider)!;
      expect(edited.start.id, 'b');
      expect((await c.read(configProvider.future)).layout.startup.screen, 'a');
    },
  );
}
