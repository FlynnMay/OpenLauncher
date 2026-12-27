import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/areas.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_host/auth_store.dart';
import 'package:openlauncher_host/history_store.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/packs/pack_secrets.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:openlauncher_links/local_host.dart' as app;
import 'package:openlauncher_links/local_host.dart' hide localHost;

export 'package:openlauncher_host/auth.dart';
export 'package:openlauncher_host/auth_store.dart';
export 'package:openlauncher_host/config_store.dart';
export 'package:openlauncher_host/edit_runner.dart';
export 'package:openlauncher_host/editor_files.dart';
export 'package:openlauncher_host/file_store.dart';
export 'package:openlauncher_host/history_store.dart';
export 'package:openlauncher_host/host.dart';
export 'package:openlauncher_host/host_api.dart';
export 'package:openlauncher_host/packs/host_packs.dart';
export 'package:openlauncher_host/packs/pack_secrets.dart';
export 'package:openlauncher_host/packs/pack_store.dart';
export 'package:openlauncher_links/local_host.dart' hide localHost;

List<Override> localHost({
  SecretStore? secrets,
  HistoryStore? history,
  AuthStore? auth,
  PackStore? packs,
  bool packsOnDisk = false,
  List<Area>? areas,
}) => [
  ...app.localHost,
  areasProvider.overrideWithValue(areas ?? allAreas),
  secretStoreProvider.overrideWithValue(secrets ?? MemorySecretStore()),
  historyStoreProvider.overrideWithValue(history ?? MemoryHistoryStore()),
  authStoreProvider.overrideWithValue(auth ?? MemoryAuthStore()),
  if (!packsOnDisk)
    packStoreProvider.overrideWithValue(packs ?? SourcePacks(const [])),
];

extension HostInTest on ProviderContainer {
  Host get host => read(hostProvider);

  Future<void> setLayout(Layout layout) =>
      host.edits.change((doc) => doc.replaceLayout(layout));

  Future<void> setConfig(Map<String, Object?> values) =>
      host.edits.change((doc) => values.forEach(doc.set));
}

class SourcePacks extends PackStore {
  SourcePacks(this.packs, {this.files = const {}})
    : super(() async => Directory('packs'));

  final List<Pack> packs;
  final Map<String, String> files;

  @override
  Future<List<Pack>> list() async => [
    for (final pack in packs)
      files.isEmpty
          ? pack
          : pack.copyWith(
              files: [
                for (final path in files.keys)
                  if (path.startsWith('${pack.id}/'))
                    path.substring(pack.id.length + 1),
              ],
            ),
  ];

  @override
  Future<Uint8List?> read(Pack pack, String path) async =>
      switch (files['${pack.id}/$path']) {
        final text? => utf8.encode(text),
        null => switch (File('packs/${pack.id}/$path')) {
          final file when file.existsSync() => file.readAsBytesSync(),
          _ => null,
        },
      };

  @override
  Future<String?> pictureAt(String picture) async {
    final file = File(picture.replaceFirst('pack:', 'packs/'));
    return file.existsSync() ? file.absolute.path : null;
  }
}
