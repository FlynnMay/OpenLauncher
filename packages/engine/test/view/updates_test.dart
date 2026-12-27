import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/save/app_version.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_engine/areas/clock/tick.dart';
import 'package:openlauncher_engine/areas/updates/update_controller.dart';
import 'package:openlauncher_engine/areas/updates/update_source.dart';
import 'package:openlauncher_engine/engine_app.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/updates.dart';

void main() {
  late FakeUpdateSource source;
  late FakeDevice platform;
  late MemoryConfigStore store;

  setUp(() {
    source = FakeUpdateSource(release(later, notes: 'Faster folders.'));
    platform = FakeDevice(const [], const []);
    store = MemoryConfigStore();
  });

  Future<void> start(WidgetTester tester, {UpdateMode? mode}) async {
    if (mode != null) {
      store.config = LauncherConfig(updates: UpdateOptions(mode: mode));
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(store),
          capabilitiesProvider.overrideWithValue(platform.capabilities),
          updateSourceProvider.overrideWithValue(source),
          nowProvider.overrideWithValue(() => tester.binding.clock.now()),
        ],
        child: const EngineApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('checks soon after starting and tells of a release once', (
    tester,
  ) async {
    await start(tester);
    expect(source.checks, 0);
    await tester.pump(firstUpdateCheck);
    await tester.pumpAndSettle();
    expect(source.checks, 1);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('Version $later'), findsOneWidget);
    expect(platform.installed, isEmpty);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    await tester.pump(updateCheckEvery);
    await tester.pumpAndSettle();
    expect(source.checks, 2);
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('does not check when updates are off', (tester) async {
    await start(tester, mode: UpdateMode.off);
    await tester.pump(firstUpdateCheck * 2);
    await tester.pumpAndSettle();
    expect(source.checks, 0);
  });

  testWidgets('set to install, waits until the TV has been left alone', (
    tester,
  ) async {
    await start(tester, mode: UpdateMode.auto);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(firstUpdateCheck);
    await tester.pumpAndSettle();
    expect(source.checks, 1);
    expect(find.text('Update available'), findsNothing);

    await tester.pump(const Duration(minutes: 4));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(minutes: 4));
    expect(platform.installed, isEmpty);
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(platform.installed, ['/cache/update.apk']);

    await tester.pump(const Duration(minutes: 10));
    expect(platform.installed, hasLength(1));
  });

  testWidgets('set to install, does not while another app is in front', (
    tester,
  ) async {
    await start(tester, mode: UpdateMode.auto);
    void pass(List<AppLifecycleState> through) =>
        through.forEach(tester.binding.handleAppLifecycleStateChanged);
    pass(const [.resumed, .inactive, .hidden, .paused]);
    await tester.pump(firstUpdateCheck);
    await tester.pump(const Duration(minutes: 10));
    expect(source.checks, 1);
    expect(platform.installed, isEmpty);
    pass(const [.hidden, .inactive, .resumed]);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(platform.installed, hasLength(1));
  });

  testWidgets('Settings checks, then offers the release and installs it', (
    tester,
  ) async {
    platform.access[Access.homeButton] = false;
    await start(tester, mode: UpdateMode.off);
    await tester.tap(find.text('Set as Home'));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, 'Updates');
    await tester.ensureVisible(tile);
    expect(find.text('Version $appVersion'), findsOneWidget);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(source.checks, 1);
    expect(
      find.text('Version $later is available. Press to install.'),
      findsOneWidget,
    );

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('OpenLauncher $later'), findsOneWidget);
    expect(find.text('Faster folders.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(platform.installed, isEmpty);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(platform.installed, ['/cache/update.apk']);
    expect(find.text('There is no TV here.'), findsOneWidget);
  });
}
