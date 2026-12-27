import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';

final configProvider =
    AsyncNotifierProvider<HostPart<LauncherConfig>, LauncherConfig>(
      () => HostPart((state) => state.config),
    );
