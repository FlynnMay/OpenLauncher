import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/access/access.dart';
import 'package:openlauncher/core/report/device_report.dart';
import 'package:openlauncher/core/updates/updates.dart';
import 'package:openlauncher/features/home/home_screen.dart';
import 'package:openlauncher/features/modules/drawers.dart';
import 'package:openlauncher/features/notifications/toast_overlay.dart';
import 'package:openlauncher/host/local_host.dart';

final _accessRecheckProvider = Provider<void>((ref) {
  final listener = AppLifecycleListener(
    onResume: () => ref.invalidate(accessProvider),
  );
  ref.onDispose(listener.dispose);
});

class OpenLauncherApp extends ConsumerWidget {
  const OpenLauncherApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(hostServerProvider);
    ref.watch(deviceReportingProvider);
    ref.watch(widgetCleanupProvider);
    ref.watch(_accessRecheckProvider);
    ref.watch(updateScheduleProvider);
    return MaterialApp(
      title: 'OpenLauncher',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.indigo, brightness: .dark),
      ),
      builder: (context, child) =>
          Stack(children: [?child, const ToastOverlay()]),
      home: const HomeScreen(),
    );
  }
}
