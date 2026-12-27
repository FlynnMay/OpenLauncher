import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher/core/access/access.dart';
import 'package:openlauncher/core/actions/actions.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/media/media_dirs.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/operations/operations.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/updates/updates.dart';
import 'package:openlauncher/core/values/values.dart';
import 'package:openlauncher/editor/editing/editor_mode.dart';
import 'package:openlauncher/editor/editing/history.dart';
import 'package:openlauncher/editor/tv/tv_api.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher/server/config_server.dart';

final List<Override> tvOverrides = [
  commandsProvider.overrideWith(
    (ref) => TvCommands(
      ref.watch(tvApiProvider),
      onRan: ref.read(historyProvider.notifier).recordChange,
    ),
  ),
  configStoreProvider.overrideWith(
    (ref) => TvConfigStore(ref.watch(tvStateProvider.future)),
  ),
  nodesProvider.overrideWith(
    (ref) async => (await ref.watch(tvStateProvider.future)).nodes,
  ),
  packsProvider.overrideWith(
    (ref) async => (await ref.watch(tvStateProvider.future)).packs,
  ),
  packLoadErrorsProvider.overrideWith(
    (ref) async => (await ref.watch(tvStateProvider.future)).packErrors,
  ),
  packReaderProvider.overrideWith((ref) => ref.watch(tvApiProvider).packFile),
  actionRunnerProvider.overrideWith(
    (ref) => TvActionRunner(
      ref,
      ref.watch(tvApiProvider),
      () => ref.read(editorModeProvider),
    ),
  ),
  accessProvider.overrideWith(
    (ref, access) async =>
        (await ref.watch(tvStateProvider.future)).access[access] ?? true,
  ),
  updateStateProvider.overrideWith(
    (ref) => ref.watch(tvStateProvider).value?.update ?? const UpdateState(),
  ),
  launcherPlatformProvider.overrideWith((ref) {
    final platform = BrowserPlatform();
    ref.listen(tvStateProvider, (_, next) {
      if (next.value case final state?) platform.hear(state.nowPlaying);
    }, fireImmediately: true);
    return platform;
  }),
  webFetcherProvider.overrideWith((ref) {
    final api = ref.watch(tvApiProvider);
    return (fetch) => api.sourceValue(fetch.id);
  }),
  configServerProvider.overrideWith((ref) async => null),
  mediaPathProvider.overrideWith(
    (ref) async =>
        (_, id) => ref.watch(tvApiProvider).mediaUrl(id),
  ),
];

class TvConfigStore implements ConfigStore {
  TvConfigStore(this._state);

  final Future<TvState> _state;

  @override
  Future<LauncherConfig> load() async => (await _state).config;

  @override
  Future<void> save(LauncherConfig config) async {
    throw StateError('The config is changed with edits, not saved.');
  }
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
