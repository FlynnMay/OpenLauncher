import 'dart:async';
import 'dart:typed_data';

import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_links/host_client.dart';

class NetworkLink implements HostLink {
  NetworkLink(this._api, this._state, {this.onRan});

  final HostClient _api;
  final Future<HostPage> Function() _state;
  final void Function()? onRan;
  final _states = StreamController<HostState>.broadcast(sync: true);

  void hear(HostState state) => _states.add(state);

  void close() => _states.close();

  @override
  Future<HostState> state() async => (await _state()).host;

  @override
  Stream<HostState> get states => _states.stream;

  @override
  Future<int> run(Edit edit, {int? basedOn}) async {
    final revision = await _api.runEdit(
      edit.toJson(),
      basedOn: basedOn ?? _api.knownRevision,
    );
    onRan?.call();
    return revision;
  }

  @override
  Future<int> undo() => _api.undoEdit();

  @override
  Future<int> redo() => _api.redoEdit();

  @override
  int get revision => _api.knownRevision ?? 0;

  @override
  Stream<EditLogEntry> get entries => _api.editEntries;

  @override
  Future<List<EditLogEntry>?> entriesAfter(int revision) =>
      _api.editEntriesAfter(revision);

  @override
  Future<Uint8List?> packFile(Pack pack, String path) =>
      _api.packFile(pack, path);

  @override
  Future<String?> packPicture(String picture) async =>
      _api.packPicture(picture);

  @override
  Future<FileAddress> files() async =>
      (_, id) => _api.mediaUrl(id);

  @override
  Future<Object?> fetch(SourceAt at) => _api.sourceValue(at.id);

  @override
  Future<void> forget(SourceAt at) => _api.forgetSourceValue(at.id);

  @override
  Future<void> send(
    String? packId, {
    required String method,
    required String url,
    String? auth,
    Map<String, String> headers = const {},
    Object? body,
  }) => _api.send({
    'pack': packId,
    'method': method,
    'url': url,
    'auth': auth,
    'headers': headers,
    'body': body,
  });

  @override
  void report(DeviceReport report) {}
}
