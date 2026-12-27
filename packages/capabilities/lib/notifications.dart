class AppNotification {
  const AppNotification({
    required this.packageName,
    required this.appLabel,
    this.title,
    this.text,
  });

  final String packageName, appLabel;
  final String? title, text;
}

abstract interface class Notifications {
  Stream<AppNotification> get notifications;
}
