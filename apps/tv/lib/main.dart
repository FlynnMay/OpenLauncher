import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_adapters_android/android_capabilities.dart';
import 'package:openlauncher_engine/areas/areas.dart';
import 'package:openlauncher_engine/areas/screens/settings_screen.dart';
import 'package:openlauncher_engine/engine_app.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_links/local_host.dart';
import 'package:openlauncher_tv/host_choice.dart';
import 'package:openlauncher_tv/pairing_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final host = await HostChoice.load();
  runApp(
    ProviderScope(
      overrides: [
        ...await HostChoice.overrides(host),
        areasProvider.overrideWithValue(allAreas),
        capabilitiesProvider.overrideWith((ref) {
          final device = AndroidDevice();
          ref.onDispose(device.dispose);
          return device.capabilities;
        }),
        settingsPagesProvider.overrideWithValue([
          if (host == null)
            const SettingsPage(
              icon: Icons.qr_code_2,
              title: 'Customise from your phone',
              subtitle:
                  'Arrange apps, folders, components and sidebars, and '
                  'choose pictures.',
              open: PairingDialog.show,
            ),
          const SettingsPage(
            icon: Icons.dns_outlined,
            title: 'Host',
            subtitle: 'Where the screens and settings are kept.',
            open: HostDialog.show,
          ),
        ]),
      ],
      child: host == null ? const _WithServer() : const EngineApp(),
    ),
  );
}

class _WithServer extends ConsumerWidget {
  const _WithServer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(hostServerProvider);
    return const EngineApp();
  }
}
