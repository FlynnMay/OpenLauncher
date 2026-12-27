import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/areas.dart';
import 'package:openlauncher_engine/areas/screens/screen_service.dart';
import 'package:openlauncher_engine/areas/variables/variables_area.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';

void main() {
  Future<ProviderContainer> launcher(List<String> screens) async {
    final c = ProviderContainer(
      overrides: [
        ...launcherOverrides,
        configStoreProvider.overrideWithValue(
          MemoryConfigStore(
            LauncherConfig(
              layout: Layout(
                inbox: '',
                screens: [for (final id in screens) Screen.empty(id)],
              ).normalised(),
            ),
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    await c.read(configProvider.future);
    return c;
  }

  Future<List<String>> screensOf(ProviderContainer c) async => [
    for (final screen in (await c.read(configProvider.future)).layout.screens)
      screen.id,
  ];

  group('ScreenService, called with no operation in between', () {
    test('adds a screen under a free id, named as asked', () async {
      final c = await launcher(['home']);
      final screens = c.read(screenServiceProvider);
      expect(await screens.add(name: 'Games'), 'Screen "games" was added.');
      expect(await screens.add(name: 'Games'), 'Screen "games-2" was added.');
      expect(await screensOf(c), ['home', 'games', 'games-2']);
      final layout = (await c.read(configProvider.future)).layout;
      expect(layout.screen('games')?.root.name, 'Games');
    });

    test('renames, copies and removes the screen it is told', () async {
      final c = await launcher(['home', 'other']);
      final screens = c.read(screenServiceProvider);
      expect(await screens.rename(id: 'other', name: 'Else'), isNull);
      expect(
        (await c.read(configProvider.future)).layout.screen('other')?.root.name,
        'Else',
      );
      expect(
        await screens.duplicate(id: 'other'),
        'Screen "other-2" was added.',
      );
      expect(await screensOf(c), ['home', 'other', 'other-2']);
      expect(
        await screens.remove(id: 'other-2'),
        'Screen "other-2" was removed.',
      );
      expect(await screensOf(c), ['home', 'other']);
    });

    test('refuses what there is no screen for, and the last screen', () async {
      final c = await launcher(['home']);
      final screens = c.read(screenServiceProvider);
      expect(await screens.open('nowhere'), 'There is no screen "nowhere".');
      expect(await screens.remove(id: 'nowhere'), 'There is no such screen.');
      expect(
        await screens.startup(id: 'nowhere'),
        'There is no screen "nowhere".',
      );
      expect(await screens.remove(id: 'home'), 'The last screen stays.');
      expect(await screensOf(c), ['home']);
    });

    test(
      'sets the startup screen and whether the last one is remembered',
      () async {
        final c = await launcher(['home', 'other']);
        final screens = c.read(screenServiceProvider);
        expect(await screens.startup(id: 'other', remember: true), isNull);
        var startup = (await c.read(configProvider.future)).layout.startup;
        expect((startup.screen, startup.remember), ('other', true));
        await screens.startup(remember: false);
        startup = (await c.read(configProvider.future)).layout.startup;
        expect((startup.screen, startup.remember), ('other', false));
      },
    );
  });

  group('VariableService, called with no operation in between', () {
    test(
      'sets on the node it names, else on the component that asked',
      () async {
        final c = await launcher(['home']);
        final variables = c.read(variableServiceProvider);
        await variables.set(
          variable: 'on',
          value: true,
          of: 'menu',
          caller: 'card',
        );
        await variables.set(variable: 'on', value: false, caller: 'card');
        await variables.set(variable: 'on', value: 1);
        expect(c.read(runtimeVarsProvider), {
          'menu': {'on': true},
          'card': {'on': false},
        });
      },
    );

    test('evaluates a text with {{ }} in it as it is set', () async {
      final c = await launcher(['home']);
      await c
          .read(variableServiceProvider)
          .set(variable: 'n', value: '{{1 + 2}}', caller: 'card');
      expect('${c.read(runtimeVarsProvider)['card']?['n']}', '3');
    });
  });

  group('the operations over the TV', () {
    late FakeDevice device;
    late ProviderContainer c;

    setUp(() {
      device = FakeDevice(const [], const []);
      c = ProviderContainer(
        overrides: [
          areasProvider.overrideWithValue(allAreas),
          capabilitiesProvider.overrideWithValue(device.capabilities),
        ],
      );
      addTearDown(c.dispose);
    });

    Future<String?> run(
      String address, [
      Map<String, Object?> args = const {},
    ]) => c.read(operationsProvider)[address]!.run(OperationRun(args));

    test('a permission is changed on the TV\'s own screen', () async {
      expect(await run('os://device/access', {'access': 'homeButton'}), isNull);
      expect(device.accessChanged, [Access.homeButton]);
    });

    test('says so when the TV has no screen for it', () async {
      device.noAccessScreen = true;
      final message = await run('os://device/access', {'access': 'homeButton'});
      expect(message, startsWith('This TV has no screen for it\n'));
      expect(device.accessChanged, isEmpty);
    });

    test('apps are opened, shown and uninstalled by package', () async {
      expect(await run('os://apps/launch', {'package': 'fake.plex'}), isNull);
      await run('os://apps/info', {'package': 'fake.plex'});
      await run('os://apps/uninstall', {'package': 'fake.kodi'});
      expect(device.launched, ['fake.plex']);
      expect(device.appActions, ['info fake.plex', 'uninstall fake.kodi']);
    });

    test('an input is switched to by id', () async {
      await run('os://inputs/switch', {'input': 'fake/HW2'});
      expect(device.launched, ['fake/HW2']);
    });

    test('a command goes to whatever is playing', () async {
      await run('os://media/command', {'command': 'playPause'});
      expect(device.mediaCommands, [MediaCommand.playPause]);
    });

    test("the TV's settings are opened", () async {
      await run('os://device/settings');
      expect(device.tvSettingsOpened, 1);
    });

    test('a device without the capability says it cannot', () async {
      final bare = ProviderContainer(
        overrides: [areasProvider.overrideWithValue(allAreas)],
      );
      addTearDown(bare.dispose);
      final launch = bare.read(operationsProvider)['os://apps/launch']!;
      await expectLater(
        () => launch.run(const OperationRun({'package': 'fake.plex'})),
        throwsUnsupportedError,
      );
    });
  });
}
