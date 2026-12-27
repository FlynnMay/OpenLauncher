enum Access {
  homeButton('Home button', "The remote's Home button opens OpenLauncher."),
  notifications(
    'Notifications',
    "Shows other apps' notifications and what is playing.",
  );

  const Access(this.label, this.use);

  final String label, use;
}

class NoSuchScreen implements Exception {
  const NoSuchScreen();
}

abstract interface class Device {
  Future<bool> hasAccess(Access access);
  Future<void> changeAccess(Access access);
  Future<void> openTvSettings();
}
