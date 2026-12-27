import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/platform/launcher_platform.dart';

export 'package:openlauncher/platform/launcher_platform.dart' show Access;

final accessProvider = FutureProvider.family<bool, Access>(
  (ref, access) => ref.watch(launcherPlatformProvider).hasAccess(access),
);

extension AccessWording on Access {
  String get label => switch (this) {
    Access.homeButton => 'Home button',
    Access.notifications => 'Notifications',
  };

  String get use => switch (this) {
    Access.homeButton => "The remote's Home button opens OpenLauncher.",
    Access.notifications =>
      "Shows other apps' notifications and what is playing.",
  };
}
