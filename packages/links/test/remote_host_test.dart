import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_engine/areas/areas.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/device_report.dart';
import 'package:openlauncher_engine/kernel/document.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_host/host.dart' show Host;
import 'package:openlauncher_host/host_server.dart';
import 'package:openlauncher_links/remote_host.dart';
import 'package:openlauncher_testing/packs.dart';

final _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];

void main() {
  late Directory folder;
  late Host host;
  late HostServer server;
  late ProviderContainer tv;
  late FakeDevice device;

  Future<void> until(Future<bool> Function() holds) async {
    for (var tries = 0; tries < 100; tries++) {
      if (await holds()) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    fail('It never came to hold');
  }

  setUp(() async {
    HttpOverrides.global = null;
    folder = await Directory.systemTemp.createTemp('openlauncher_host');
    final system = BundledPacks({'system': folderZip('system')});
    host = Host.inFolder(
      () async => folder,
      packs: (name) async =>
          (await system.load('assets/packs/$name')).buffer.asUint8List(),
    );
    server = (await host.serve(port: 18080))!;
    host.auth.pairing.open();
    final address = await pairWithHost(
      Uri.parse('http://127.0.0.1:${server.port}'),
      host.auth.pairing.value!,
      'Lounge TV',
    );
    final icon = await File('${folder.path}/icon.png').writeAsBytes(_png);
    device = FakeDevice([
      InstalledApp(
        packageName: 'a',
        label: 'A',
        isBanner: false,
        iconPath: icon.path,
      ),
    ], const []);
    tv = ProviderContainer(
      overrides: [
        ...await remoteHost(address),
        areasProvider.overrideWithValue(allAreas),
        capabilitiesProvider.overrideWithValue(device.capabilities),
      ],
    );
    tv.listen(deviceReportingProvider, (_, _) {});
    tv.listen(configProvider, (_, _) {});
  });

  tearDown(() async {
    tv.dispose();
    await server.close();
    await host.close();
    await folder.delete(recursive: true);
  });

  test('a TV takes its screens and packs from a host elsewhere', () async {
    final config = await tv.read(configProvider.future);
    expect(config.layout.startup.screen, 'system:home');
    final nodes = await tv.read(nodesProvider.future);
    expect(nodes.byId('system:app/a')?.name, 'A');
    expect(nodes.byId('system:settings'), isNotNull);
  });

  test('the host is told of the device, its pictures with it', () async {
    await until(
      () async => (await host.clients.nodes()).byId('system:app/a') != null,
    );
    final app = (await host.clients.nodes()).byId('system:app/a')!;
    final picture = app.data[NodePicture.icon]! as String;
    expect(picture, startsWith('${folder.path}/client-pictures/'));
    expect(picture, endsWith('.png'));
    expect(await File(picture).readAsBytes(), _png);
  });

  test('an edit on either side reaches the other', () async {
    await tv.read(configProvider.future);
    final link = tv.read(hostLinkProvider);
    await link.change(
      await tv.read(documentProvider.future),
      (doc) => doc.addScreen(id: 'mine'),
    );
    expect((await host.config()).layout.screen('mine'), isNotNull);
    await host.edits.change((doc) => doc.addScreen(id: 'theirs'));
    await until(
      () async =>
          tv.read(configProvider).value?.layout.screen('theirs') != null,
    );
  });

  test('a step asked of the host is done on the TV', () async {
    await until(() async => !host.clients.isEmpty);
    await host.clients.run(const Step('open', node: 'system:app/a'));
    expect(device.launched, ['a']);
    await expectLater(
      host.clients.run(const Step('dance', node: 'system:app/a')),
      throwsException,
    );
  });
}
