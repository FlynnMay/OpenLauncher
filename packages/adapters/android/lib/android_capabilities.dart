import 'dart:async';

import 'package:flutter/services.dart';
import 'package:openlauncher_adapters_android/launcher_api.g.dart' as api;
import 'package:openlauncher_capabilities/capabilities.dart';

class AndroidDevice
    implements
        Apps,
        Inputs,
        MediaPlayer,
        AppWidgets,
        Device,
        UpdateInstaller,
        Notifications,
        api.LauncherFlutterApi {
  AndroidDevice() {
    api.LauncherFlutterApi.setUp(this);
  }

  final _host = api.LauncherHostApi();
  final _appsChanged = StreamController<void>.broadcast();
  final _inputsChanged = StreamController<void>.broadcast();
  final _nowPlayingChanged = StreamController<void>.broadcast();
  final _notifications = StreamController<AppNotification>.broadcast();

  Capabilities get capabilities => Capabilities(
    apps: this,
    inputs: this,
    mediaPlayer: this,
    appWidgets: this,
    device: this,
    updates: this,
    notifications: this,
  );

  @override
  Future<List<InstalledApp>> listApps() async => [
    for (final app in await _host.listApps())
      InstalledApp(
        packageName: app.packageName,
        label: app.label,
        isBanner: app.isBanner,
        iconPath: app.iconPath,
      ),
  ];

  @override
  Stream<void> get appsChanged => _appsChanged.stream;

  @override
  Future<void> launchApp(String packageName) => _host.launchApp(packageName);

  @override
  Future<void> openAppInfo(String packageName) =>
      _host.openAppInfo(packageName);

  @override
  Future<void> uninstallApp(String packageName) =>
      _host.uninstallApp(packageName);

  @override
  Future<List<TvInput>> listInputs() async => [
    for (final input in await _host.listInputs())
      TvInput(
        id: input.id,
        label: input.label,
        type: TvInputType.values.byName(input.type.name),
      ),
  ];

  @override
  Stream<void> get inputsChanged => _inputsChanged.stream;

  @override
  Future<void> switchToInput(String inputId) => _host.switchToInput(inputId);

  @override
  Future<NowPlaying?> nowPlaying() async =>
      switch (await _host.getNowPlaying()) {
        final playing? => NowPlaying(
          packageName: playing.packageName,
          appLabel: playing.appLabel,
          playing: playing.playing,
          title: playing.title,
          artist: playing.artist,
          artPath: playing.artPath,
        ),
        null => null,
      };

  @override
  Stream<void> get nowPlayingChanged => _nowPlayingChanged.stream;

  @override
  Future<void> sendMediaCommand(MediaCommand command) =>
      _host.sendMediaCommand(api.MediaCommand.values.byName(command.name));

  @override
  Future<List<WidgetProvider>> listWidgetProviders() async => [
    for (final provider in await _host.listWidgetProviders())
      WidgetProvider(
        id: provider.id,
        label: provider.label,
        appLabel: provider.appLabel,
      ),
  ];

  @override
  Future<int?> bindWidget(String itemId, String provider) =>
      _host.bindWidget(itemId, provider);

  @override
  Future<void> pruneWidgets(List<String> itemIds) =>
      _host.pruneWidgets(itemIds);

  @override
  Future<bool> hasAccess(Access access) =>
      _host.hasAccess(api.Access.values.byName(access.name));

  @override
  Future<void> changeAccess(Access access) async {
    try {
      await _host.changeAccess(api.Access.values.byName(access.name));
    } on PlatformException {
      throw const NoSuchScreen();
    }
  }

  @override
  Future<void> openTvSettings() => _host.openTvSettings();

  @override
  Future<String> installUpdate(String path) => _host.installUpdate(path);

  @override
  Stream<AppNotification> get notifications => _notifications.stream;

  @override
  void onAppsChanged() => _appsChanged.add(null);

  @override
  void onInputsChanged() => _inputsChanged.add(null);

  @override
  void onNowPlayingChanged() => _nowPlayingChanged.add(null);

  @override
  void onNotification(api.AppNotification notification) => _notifications.add(
    AppNotification(
      packageName: notification.packageName,
      appLabel: notification.appLabel,
      title: notification.title,
      text: notification.text,
    ),
  );

  void dispose() {
    api.LauncherFlutterApi.setUp(null);
    _appsChanged.close();
    _inputsChanged.close();
    _nowPlayingChanged.close();
    _notifications.close();
  }
}
