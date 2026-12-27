import 'package:openlauncher_capabilities/app_widgets.dart';
import 'package:openlauncher_capabilities/apps.dart';
import 'package:openlauncher_capabilities/device.dart';
import 'package:openlauncher_capabilities/inputs.dart';
import 'package:openlauncher_capabilities/media_player.dart';
import 'package:openlauncher_capabilities/notifications.dart';
import 'package:openlauncher_capabilities/updates.dart';

export 'app_widgets.dart';
export 'apps.dart';
export 'device.dart';
export 'inputs.dart';
export 'media_player.dart';
export 'notifications.dart';
export 'updates.dart';

class Capabilities {
  const Capabilities({
    this.apps,
    this.inputs,
    this.mediaPlayer,
    this.appWidgets,
    this.device,
    this.updates,
    this.notifications,
  });

  final Apps? apps;
  final Inputs? inputs;
  final MediaPlayer? mediaPlayer;
  final AppWidgets? appWidgets;
  final Device? device;
  final UpdateInstaller? updates;
  final Notifications? notifications;
}
