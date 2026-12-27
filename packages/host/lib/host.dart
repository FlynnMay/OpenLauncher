import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/sources/asked_source_id.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_host/auth.dart';
import 'package:openlauncher_host/auth_store.dart';
import 'package:openlauncher_host/client_pictures.dart';
import 'package:openlauncher_host/clients.dart';
import 'package:openlauncher_host/config_store.dart';
import 'package:openlauncher_host/edit_runner.dart';
import 'package:openlauncher_host/file_store.dart';
import 'package:openlauncher_host/history_store.dart';
import 'package:openlauncher_host/host_api.dart';
import 'package:openlauncher_host/host_server.dart';
import 'package:openlauncher_host/json_file.dart';
import 'package:openlauncher_host/packs/host_packs.dart';
import 'package:openlauncher_host/packs/pack_secrets.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:openlauncher_host/web_fetcher.dart';
import 'package:openlauncher_protocol/protocol.dart';
import 'package:path/path.dart' as p;

export 'package:openlauncher_protocol/protocol.dart';

class Host {
  Host({
    required this._store,
    required PackStore packs,
    required SecretStore secrets,
    required HistoryStore history,
    required FileFolders files,
    Folder? pictures,
    required this.auth,
    this.editorFiles = noBundle,
    WebFetcher? fetcher,
  }) : fetcher = fetcher ?? WebFetcher() {
    this.packs = HostPacks(
      packs,
      PackSecrets(secrets),
      this.fetcher,
      () async => (await config()).overrides,
    );
    this.files = FileStore(files, config);
    this.pictures = ClientPictures(
      pictures ?? () => files(FileUse.picture),
      packs,
      this.files,
    );
    edits = EditRunner(this, history);
    packs.onChanged = () {
      this.packs.readAgain();
      return changed();
    };
  }

  factory Host.inFolder(
    Folder folder, {
    Bundle packs = noBundle,
    Bundle editorFiles = noBundle,
    http.Client? client,
    Set<String> hosts = const {},
  }) => Host(
    store: FileConfigStore(folder),
    packs: PackStore(
      () async => _inside(await folder(), 'packs'),
      bundle: packs,
    ),
    secrets: FileSecretStore(folder),
    history: FileHistoryStore(folder),
    files: (use) async => _inside(await folder(), use.folder),
    pictures: () async => _inside(await folder(), 'client-pictures'),
    auth: Authenticator(FileAuthStore(folder), hosts: hosts),
    editorFiles: editorFiles,
    fetcher: WebFetcher(client: client),
  );

  final ConfigStore _store;
  final Authenticator auth;
  final Bundle editorFiles;
  final WebFetcher fetcher;
  late final HostPacks packs;
  late final FileStore files;
  late final EditRunner edits;
  HostApi? _api;
  HostApi get api => _api ??= HostApi(this);
  final _states = StreamController<HostState>.broadcast(sync: true);

  final clients = Clients();
  late final ClientPictures pictures;

  Stream<HostState> get states => _states.stream;

  Future<LauncherConfig>? _config;

  Future<LauncherConfig> config() => _config ??= _load();

  Future<HostState> state() async {
    final secrets = await packs.secrets.all();
    return HostState(
      config: await config(),
      packs: await packs.installed(),
      secrets: {
        for (final MapEntry(:key, :value) in secrets.entries)
          key: value.keys.toSet(),
      },
      secretsVersion: packs.secrets.version,
    );
  }

  Future<void> changed() async {
    if (_states.isClosed) return;
    final next = await state();
    if (!_states.isClosed) _states.add(next);
  }

  Future<void> clientChanged() async => _api?.publish();

  Future<void> keep(LauncherConfig config) async {
    _config = Future.value(config);
    await _store.save(config);
    await changed();
  }

  Future<Layout> startingLayout() async =>
      (await packs.all()).starting?.starting ?? Layout.blank();

  Future<Map<String, Prefab>> shippedPrefabs() async =>
      (await packs.all()).prefabs;

  Future<Document> document() async {
    final config = await this.config();
    final shipped = await shippedPrefabs();
    final prefabs = {
      ...shipped,
      for (final prefab in config.prefabs) prefab.id: prefab,
    };
    return Document(
      layout: layoutWith(config.layout, await clients.nodes(), prefabs),
      settings: config.open,
      layoutIsTheUsers: config.ownLayout,
      startingLayout: await startingLayout(),
      prefabs: prefabs,
      shippedPrefabs: shipped,
    );
  }

  Future<SourceAt?> sourceAt(String? id) async {
    if (id == null) return null;
    final packs = await this.packs.all();
    if (AskedSourceId.parse(id) case final asked?) {
      final pack = packs.find(asked.pack);
      final request = pack?.sources[asked.source]
          ?.askedWith(asked.args, await this.packs.valuesOf(pack))
          ?.request;
      return request == null ? null : (id: id, source: request);
    }
    final config = await this.config();
    final nodes = [...await clients.nodes(), ...config.nodes];
    return [
      nodes.byId(id)?.source?.at(id),
      for (final node in [...nodes, ...config.layout.all])
        node.source?.at(node.id),
      _packSource(packs, id, await this.packs.valuesOf(packs.ownerOf(id))),
    ].nonNulls.where((at) => at.id == id).firstOrNull;
  }

  static SourceAt? _packSource(
    Packs packs,
    String id,
    Map<String, Object?> values,
  ) {
    final source = packs.ownerOf(id)?.sources[id.split(':').last];
    final request = source?.askedWith(const {}, values)?.request;
    return request == null ? null : (id: id, source: request);
  }

  Future<Json> page() async {
    final document = await this.document();
    final report = await clients.report();
    final state = await this.state();
    return {
      ...state.toJson(layout: document.layout, fileId: FileStore.idOf),
      ...report
          .withPictures(
            icon: (node, picture) =>
                '/api/icon?id=${Uri.encodeQueryComponent(node.id)}'
                '&v=${picture.hashCode.toRadixString(36)}',
            cover: (path) =>
                '/api/playing/art?id='
                '${Uri.encodeQueryComponent(p.basename(path))}',
          )
          .toJson(),
    };
  }

  Future<HostServer?> serve({int port = HostServer.preferredPort}) =>
      HostServer.start(api.handle, port: port);

  Future<Uint8List?> packFile(Pack pack, String path) =>
      packs.store.read(pack, path);

  Future<void> close() async {
    clients.clear();
    _api?.close();
    edits.close();
    fetcher.close();
    await _states.close();
  }

  Future<LauncherConfig> _load() async {
    final config = await _store.load();
    if (config.ownLayout) return config;
    return config.copyWith(layout: await startingLayout(), ownLayout: false);
  }

  static Directory _inside(Directory folder, String name) =>
      Directory(p.join(folder.path, name));
}
