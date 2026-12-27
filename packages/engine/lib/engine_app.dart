import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/device_report.dart';
import 'package:openlauncher_engine/view/home_screen.dart';

class EngineApp extends ConsumerWidget {
  const EngineApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final areas = ref.watch(areasProvider);
    ref.watch(deviceReportingProvider);
    for (final running in areas.expand((area) => area.running)) {
      ref.watch(running);
    }
    return MaterialApp(
      title: 'OpenLauncher',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.indigo, brightness: .dark),
      ),
      builder: (context, child) =>
          Stack(children: [?child, ...areas.expand((area) => area.layers)]),
      home: const HomeScreen(),
    );
  }
}
