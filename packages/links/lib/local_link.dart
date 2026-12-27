import 'dart:typed_data';

import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_host/host.dart';

class LocalLink implements HostLink {
  LocalLink(this._host);

  final Host _host;

  @override
  Future<HostState> state() => _host.state();

  @override
  Stream<HostState> get states => _host.states;

  @override
  Future<int> run(Edit edit, {int? basedOn}) =>
      _host.edits.run(edit, basedOn: basedOn);

  @override
  Future<int> undo() => _host.edits.undo();

  @override
  Future<int> redo() => _host.edits.redo();

  @override
  int get revision => _host.edits.revision;

  @override
  Stream<EditLogEntry> get entries => _host.edits.entries;

  @override
  Future<List<EditLogEntry>?> entriesAfter(int revision) async =>
      _host.edits.entriesAfter(revision);

  @override
  Future<Uint8List?> packFile(Pack pack, String path) =>
      _host.packs.store.read(pack, path);

  @override
  Future<String?> packPicture(String picture) =>
      _host.packs.store.pictureAt(picture);

  @override
  Future<FileAddress> files() => _host.files.addresses();

  @override
  Future<Object?> fetch(SourceAt at) => _host.packs.fetch(at);

  @override
  Future<void> forget(SourceAt at) => _host.packs.forget(at);

  @override
  Future<void> send(
    String? packId, {
    required String method,
    required String url,
    String? auth,
    Map<String, String> headers = const {},
    Object? body,
  }) => _host.packs.send(
    packId,
    method: method,
    url: url,
    auth: auth,
    headers: headers,
    body: body,
  );

  @override
  void report(DeviceReport report) => _host.clientChanged();
}
