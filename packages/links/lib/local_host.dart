import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:http/http.dart' as http;
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/device_report.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_host/auth.dart';
import 'package:openlauncher_host/auth_store.dart';
import 'package:openlauncher_host/clients.dart';
import 'package:openlauncher_host/config_store.dart';
import 'package:openlauncher_host/history_store.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/host_server.dart';
import 'package:openlauncher_host/packs/pack_secrets.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:openlauncher_host/web_fetcher.dart';
import 'package:openlauncher_links/local_link.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final configStoreProvider = Provider<ConfigStore>(
  (ref) => FileConfigStore(getApplicationSupportDirectory),
);

final secretStoreProvider = Provider<SecretStore>(
  (ref) => FileSecretStore(getApplicationSupportDirectory),
);

final historyStoreProvider = Provider<HistoryStore>(
  (ref) => FileHistoryStore(getApplicationSupportDirectory),
);

final authStoreProvider = Provider<AuthStore>(
  (ref) => FileAuthStore(getApplicationSupportDirectory),
);

final authProvider = Provider<Authenticator>(
  (ref) => Authenticator(ref.watch(authStoreProvider)),
);

final fileFolderProvider = FutureProvider.family<Directory, FileUse>(
  (ref, use) => _inSupport(use.folder),
);

final clientPicturesProvider = FutureProvider<Directory>(
  (ref) => _inSupport('client-pictures'),
);

final packsDirProvider = FutureProvider<Directory>(
  (ref) => _inSupport('packs'),
);

final bundledPacksProvider = Provider<AssetBundle>((ref) => rootBundle);

final httpClientProvider = Provider<http.Client>((ref) => http.Client());

final webFetcherProvider = Provider<Fetch?>((ref) => null);

final packStoreProvider = Provider<PackStore>((ref) {
  final folder = ref.watch(packsDirProvider.future);
  return PackStore(
    () => folder,
    bundle: assetsIn('assets/packs/', ref.watch(bundledPacksProvider)),
  );
});

final hostProvider = Provider<Host>((ref) {
  final host = Host(
    store: ref.watch(configStoreProvider),
    packs: ref.watch(packStoreProvider),
    secrets: ref.watch(secretStoreProvider),
    history: ref.watch(historyStoreProvider),
    files: (use) => ref.container.read(fileFolderProvider(use).future),
    pictures: () => ref.container.read(clientPicturesProvider.future),
    auth: ref.watch(authProvider),
    editorFiles: assetsIn('assets/editor/', rootBundle),
    fetcher: WebFetcher(
      client: ref.watch(httpClientProvider),
      fetch: ref.watch(webFetcherProvider),
    ),
  );
  host.clients['here'] = _ThisClient(ref.container);
  ref.onDispose(host.close);
  return host;
});

final hostServerProvider = FutureProvider<HostServer?>((ref) async {
  final server = await ref.watch(hostProvider).serve();
  ref.onDispose(() => server?.close());
  return server;
});

final List<Override> localHost = [
  hostLinkProvider.overrideWith((ref) => LocalLink(ref.watch(hostProvider))),
];

Bundle assetsIn(String folder, AssetBundle assets) => (name) async {
  try {
    return Uint8List.sublistView(await assets.load('$folder$name'));
  } on FlutterError {
    return null;
  }
};

class _ThisClient implements Client {
  _ThisClient(this._providers);

  final ProviderContainer _providers;

  @override
  Future<List<Node>> nodes() => _providers.read(nodesProvider.future);

  @override
  Future<DeviceReport> report() => _providers.read(deviceReportProvider.future);

  @override
  Future<String?> run(Step step) =>
      _providers.read(actionRunnerProvider).run(step);
}

Future<Directory> _inSupport(String name) async =>
    Directory(p.join((await getApplicationSupportDirectory()).path, name));
