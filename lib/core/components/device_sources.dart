import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/platform/launcher_platform.dart';

final installedAppsProvider =
    AsyncNotifierProvider<InstalledAppsNotifier, List<InstalledApp>>(
      InstalledAppsNotifier.new,
    );

final tvInputsProvider = AsyncNotifierProvider<TvInputsNotifier, List<TvInput>>(
  TvInputsNotifier.new,
);

abstract class _DeviceListNotifier<T> extends AsyncNotifier<List<T>> {
  Future<List<T>> load(LauncherPlatform platform);
  Stream<void> changes(LauncherPlatform platform);

  int _generation = 0;

  @override
  Future<List<T>> build() {
    final platform = ref.watch(launcherPlatformProvider);
    final sub = changes(platform).listen((_) => _refresh(platform));
    ref.onDispose(sub.cancel);
    return load(platform);
  }

  Future<void> _refresh(LauncherPlatform platform) async {
    final generation = ++_generation;
    final next = await AsyncValue.guard(() => load(platform));
    if (ref.mounted && generation == _generation) state = next;
  }
}

class InstalledAppsNotifier extends _DeviceListNotifier<InstalledApp> {
  @override
  Future<List<InstalledApp>> load(LauncherPlatform platform) =>
      platform.listApps();

  @override
  Stream<void> changes(LauncherPlatform platform) => platform.appsChanged;
}

class TvInputsNotifier extends _DeviceListNotifier<TvInput> {
  @override
  Future<List<TvInput>> load(LauncherPlatform platform) =>
      platform.listInputs();

  @override
  Stream<void> changes(LauncherPlatform platform) => platform.inputsChanged;
}

final nowPlayingProvider =
    AsyncNotifierProvider<NowPlayingNotifier, NowPlaying?>(
      NowPlayingNotifier.new,
    );

class NowPlayingNotifier extends AsyncNotifier<NowPlaying?> {
  int _generation = 0;

  @override
  Future<NowPlaying?> build() {
    final platform = ref.watch(launcherPlatformProvider);
    final subscription = platform.nowPlayingChanged.listen((_) async {
      final generation = ++_generation;
      final next = await AsyncValue.guard(platform.nowPlaying);
      if (ref.mounted && generation == _generation) state = next;
    });
    ref.onDispose(subscription.cancel);
    return platform.nowPlaying();
  }
}

final widgetProvidersProvider = FutureProvider<List<WidgetProvider>>((ref) {
  final platform = ref.watch(launcherPlatformProvider);
  final subscription = platform.appsChanged.listen((_) => ref.invalidateSelf());
  ref.onDispose(subscription.cancel);
  return platform.listWidgetProviders();
});
