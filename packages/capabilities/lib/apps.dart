class InstalledApp {
  const InstalledApp({
    required this.packageName,
    required this.label,
    required this.isBanner,
    this.iconPath,
  });

  final String packageName, label;
  final bool isBanner;
  final String? iconPath;
}

abstract interface class Apps {
  Future<List<InstalledApp>> listApps();
  Stream<void> get appsChanged;
  Future<void> launchApp(String packageName);
  Future<void> openAppInfo(String packageName);
  Future<void> uninstallApp(String packageName);
}
