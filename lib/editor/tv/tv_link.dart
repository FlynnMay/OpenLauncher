import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher/core/actions/actions.dart';
import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher/core/operations/operations.dart';
import 'package:openlauncher/editor/editing/editor_mode.dart';
import 'package:openlauncher/editor/editing/history.dart';
import 'package:openlauncher/editor/tv/tv_api.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/sources/source.dart';

final List<Override> tvOverrides = [
  hostLinkProvider.overrideWith((ref) {
    final link = NetworkLink(
      ref.watch(tvApiProvider),
      () => ref.read(tvStateProvider.future),
      onRan: ref.read(historyProvider.notifier).recordChange,
    );
    ref.listen(tvStateProvider, (_, next) {
      if (next.value case final state?) link.hear(state.host);
    });
    ref.onDispose(link.close);
    return link;
  }),
  observedReportProvider.overrideWith(
    (ref) async => (await ref.watch(tvStateProvider.future)).report,
  ),
  actionRunnerProvider.overrideWith(
    (ref) => TvActionRunner(
      ref,
      ref.watch(tvApiProvider),
      () => ref.read(editorModeProvider),
    ),
  ),
  launcherPlatformProvider.overrideWith((ref) {
    final platform = BrowserPlatform();
    ref.listen(tvStateProvider, (_, next) {
      if (next.value case final state?) platform.hear(state.nowPlaying);
    }, fireImmediately: true);
    return platform;
  }),
];

class NetworkLink implements HostLink {
  NetworkLink(this._api, this._state, {this.onRan});

  final TvApi _api;
  final Future<TvState> Function() _state;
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

class BrowserPlatform extends FakeLauncherPlatform {
  BrowserPlatform() : super(const [], const []);

  void hear(NowPlaying? now) {
    playing = now;
    notifyNowPlayingChanged();
  }
}

class TvActionRunner extends ActionRunner {
  TvActionRunner(super.ref, this._api, this._mode);

  final TvApi _api;
  final EditorMode Function() _mode;

  static bool _onTv(Operation operation) =>
      operation.onDevice ||
      operation.address.startsWith('${Operation.launcher}updates/') ||
      operation.address.startsWith('${Operation.launcher}sources/') ||
      isWebAddress(operation.address);

  @override
  Future<String?> carryOut(Operation operation, Step step, OperationRun run) =>
      switch (_mode()) {
        EditorMode.remote => _api.step(step),
        EditorMode.test when _onTv(operation) => Future.value(
          _wouldHaveDone(operation, run),
        ),
        EditorMode.edit when _onTv(operation) => _api.step(step),
        _ => super.carryOut(operation, step, run),
      };

  static String _wouldHaveDone(Operation operation, OperationRun run) {
    final label = operation.label;
    final what = label.substring(0, 1).toLowerCase() + label.substring(1);
    final given = run.args.entries.map((e) => '${e.key}: ${e.value}');
    return 'Test: would $what${given.isEmpty ? '' : ' (${given.join(', ')})'}';
  }
}
