import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/save/app_version.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_editor/settings/update_settings.dart';
import 'package:openlauncher_engine/areas/updates/update_source.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/updates.dart';

void main() {
  final source = FakeUpdateSource(release(later, notes: 'Faster folders.'));
  final platform = FakeDevice(const [], const []);
  final store = MemoryConfigStore();

  testWidgets('the editor sets what is done, checks and installs', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(store),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
          updateSourceProvider.overrideWithValue(source),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: UpdateSettings())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Updates'));
    await tester.pumpAndSettle();
    expect(find.text('Version $appVersion'), findsOneWidget);
    expect(find.text('Install'), findsNothing);

    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.text('Version $later is available'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Install'));
    await tester.pumpAndSettle();
    expect(platform.installed, ['/cache/update.apk']);

    await tester.tap(find.text('Notify'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off').last);
    await tester.pumpAndSettle();
    expect(store.config.updates.mode, UpdateMode.off);
  });
}
