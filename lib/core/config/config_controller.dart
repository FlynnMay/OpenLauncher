import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config_store.dart';
import 'package:openlauncher/core/config/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';

final configProvider = AsyncNotifierProvider<ConfigController, LauncherConfig>(
  ConfigController.new,
);

class ConfigController extends AsyncNotifier<LauncherConfig> {
  @override
  Future<LauncherConfig> build() => ref.watch(configStoreProvider).load();

  Future<void> _lastUpdate = Future.value();

  Future<void> _update(LauncherConfig Function(LauncherConfig) change) {
    final turn = _lastUpdate.catchError((Object _) {}).then((_) async {
      final next = change(await future);
      state = AsyncData(next);
      await ref.read(configStoreProvider).save(next);
    });
    _lastUpdate = turn;
    return turn;
  }

  Future<void> setLayout(Layout layout) =>
      _update((config) => _withLayout(config, layout.normalised()));

  Future<void> revertLayout() async {
    final start = await ref.read(startingLayoutProvider.future);
    await _update(
      (config) => _withLayout(config, start.layout, ownLayout: false),
    );
  }

  static LauncherConfig _withLayout(
    LauncherConfig config,
    Layout layout, {
    bool ownLayout = true,
  }) {
    return config.copyWith(layout: layout, ownLayout: ownLayout);
  }

  Future<void> patch(Map<String, Object?> json) =>
      _update((config) => config.patched(json));
}
