import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/launcher_api.g.dart',
    kotlinOut: '../../../apps/tv/android/app/src/main/kotlin/com/maypoint/openlauncher/LauncherApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.maypoint.openlauncher'),
    dartPackageName: 'openlauncher',
  ),
)
class InstalledApp {
  InstalledApp({
    required this.packageName,
    required this.label,
    required this.isBanner,
    this.iconPath,
  });

  String packageName;
  String label;

  String? iconPath;

  bool isBanner;
}

enum TvInputType { hdmi, tuner, analog, other }

class TvInput {
  TvInput({required this.id, required this.label, required this.type});

  String id;
  String label;
  TvInputType type;
}

enum Access { homeButton, notifications }

class NowPlaying {
  NowPlaying({
    required this.packageName,
    required this.appLabel,
    required this.playing,
    this.title,
    this.artist,
    this.artPath,
  });

  String packageName;
  String appLabel;
  String? title;
  String? artist;

  String? artPath;
  bool playing;
}

enum MediaCommand { playPause, next, previous }

class AppNotification {
  AppNotification({
    required this.packageName,
    required this.appLabel,
    this.title,
    this.text,
  });

  String packageName;
  String appLabel;
  String? title;
  String? text;
}

class WidgetProvider {
  WidgetProvider({
    required this.id,
    required this.label,
    required this.appLabel,
  });

  String id;
  String label;
  String appLabel;
}

@HostApi()
abstract class LauncherHostApi {
  @async
  List<InstalledApp> listApps();

  void launchApp(String packageName);

  @async
  List<TvInput> listInputs();

  void switchToInput(String inputId);

  bool hasAccess(Access access);

  void changeAccess(Access access);

  void openTvSettings();

  void openAppInfo(String packageName);

  void uninstallApp(String packageName);

  @async
  String installUpdate(String path);

  @async
  NowPlaying? getNowPlaying();

  void sendMediaCommand(MediaCommand command);

  List<WidgetProvider> listWidgetProviders();

  @async
  int? bindWidget(String itemId, String provider);

  void pruneWidgets(List<String> itemIds);
}

@FlutterApi()
abstract class LauncherFlutterApi {
  void onAppsChanged();

  void onInputsChanged();

  void onNowPlayingChanged();

  void onNotification(AppNotification notification);
}
