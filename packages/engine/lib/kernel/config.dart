import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';

final configProvider =
    AsyncNotifierProvider<HostPart<LauncherConfig>, LauncherConfig>(
      () => HostPart((state) => state.config),
    );
