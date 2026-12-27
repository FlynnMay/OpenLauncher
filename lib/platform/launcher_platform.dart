import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/platform/fake_launcher_platform.dart';
import 'package:openlauncher/platform/launcher_api.g.dart';

export 'fake_launcher_platform.dart';
export 'launcher_api.g.dart'
    show
        Access,
        AppNotification,
        InstalledApp,
        MediaCommand,
        NowPlaying,
        TvInput,
        TvInputType,
        WidgetProvider;

abstract class LauncherPlatform {
  Future<List<InstalledApp>> listApps();
  Future<void> launchApp(String packageName);

  Stream<void> get appsChanged;

  Future<List<TvInput>> listInputs();
  Future<void> switchToInput(String inputId);

  Stream<void> get inputsChanged;

  Future<bool> hasAccess(Access access);

  Future<void> changeAccess(Access access);

  Future<void> openTvSettings();

  Future<String> installUpdate(String path);

  Future<void> openAppInfo(String packageName);

  Future<void> uninstallApp(String packageName);

  Future<NowPlaying?> nowPlaying();
  Future<void> sendMediaCommand(MediaCommand command);

  Stream<void> get nowPlayingChanged;

  Stream<AppNotification> get notifications;

  Future<List<WidgetProvider>> listWidgetProviders();

  Future<int?> bindWidget(String itemId, String provider);
  Future<void> pruneWidgets(List<String> itemIds);
}

final launcherPlatformProvider = Provider<LauncherPlatform>((ref) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final platform = AndroidLauncherPlatform();
    ref.onDispose(platform.dispose);
    return platform;
  }
  return FakeLauncherPlatform();
});

class AndroidLauncherPlatform implements LauncherPlatform, LauncherFlutterApi {
  AndroidLauncherPlatform() {
    LauncherFlutterApi.setUp(this);
  }

  final _host = LauncherHostApi();
  final _appsChanged = StreamController<void>.broadcast();
  final _inputsChanged = StreamController<void>.broadcast();
  final _nowPlayingChanged = StreamController<void>.broadcast();
  final _notifications = StreamController<AppNotification>.broadcast();

  @override
  Future<List<InstalledApp>> listApps() => _host.listApps();

  @override
  Future<void> launchApp(String packageName) => _host.launchApp(packageName);

  @override
  Stream<void> get appsChanged => _appsChanged.stream;

  @override
  void onAppsChanged() => _appsChanged.add(null);

  @override
  Future<List<TvInput>> listInputs() => _host.listInputs();

  @override
  Future<void> switchToInput(String inputId) => _host.switchToInput(inputId);

  @override
  Stream<void> get inputsChanged => _inputsChanged.stream;

  @override
  void onInputsChanged() => _inputsChanged.add(null);

  @override
  Future<bool> hasAccess(Access access) => _host.hasAccess(access);

  @override
  Future<void> changeAccess(Access access) => _host.changeAccess(access);

  @override
  Future<void> openTvSettings() => _host.openTvSettings();

  @override
  Future<String> installUpdate(String path) => _host.installUpdate(path);

  @override
  Future<void> openAppInfo(String packageName) =>
      _host.openAppInfo(packageName);

  @override
  Future<void> uninstallApp(String packageName) =>
      _host.uninstallApp(packageName);

  @override
  Future<NowPlaying?> nowPlaying() => _host.getNowPlaying();

  @override
  Future<void> sendMediaCommand(MediaCommand command) =>
      _host.sendMediaCommand(command);

  @override
  Stream<void> get nowPlayingChanged => _nowPlayingChanged.stream;

  @override
  void onNowPlayingChanged() => _nowPlayingChanged.add(null);

  @override
  Stream<AppNotification> get notifications => _notifications.stream;

  @override
  void onNotification(AppNotification notification) =>
      _notifications.add(notification);

  @override
  Future<List<WidgetProvider>> listWidgetProviders() =>
      _host.listWidgetProviders();

  @override
  Future<int?> bindWidget(String itemId, String provider) =>
      _host.bindWidget(itemId, provider);

  @override
  Future<void> pruneWidgets(List<String> itemIds) =>
      _host.pruneWidgets(itemIds);

  void dispose() {
    LauncherFlutterApi.setUp(null);
    _appsChanged.close();
    _inputsChanged.close();
    _nowPlayingChanged.close();
    _notifications.close();
  }
}
