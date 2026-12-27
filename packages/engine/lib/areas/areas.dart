import 'package:openlauncher_engine/areas/apps/apps_area.dart';
import 'package:openlauncher_engine/areas/clock/clock_area.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/areas/inputs/inputs_area.dart';
import 'package:openlauncher_engine/areas/notifications/notifications_area.dart';
import 'package:openlauncher_engine/areas/now_playing/now_playing_area.dart';
import 'package:openlauncher_engine/areas/overlays/overlays_area.dart';
import 'package:openlauncher_engine/areas/screens/screens_area.dart';
import 'package:openlauncher_engine/areas/sources/sources_area.dart';
import 'package:openlauncher_engine/areas/updates/updates_area.dart';
import 'package:openlauncher_engine/areas/variables/variables_area.dart';
import 'package:openlauncher_engine/areas/widgets/widgets_area.dart';
import 'package:openlauncher_engine/kernel/area.dart';

final allAreas = <Area>[
  appsArea,
  inputsArea,
  nowPlayingArea,
  deviceArea,
  screensArea,
  sourcesArea,
  updatesArea,
  overlaysArea,
  variablesArea,
  widgetsArea,
  clockArea,
  notificationsArea,
];
