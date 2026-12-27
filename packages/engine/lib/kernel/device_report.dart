import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';

final deviceReportProvider = FutureProvider<DeviceReport>((ref) async {
  final areas = ref.watch(areasProvider);
  var report = DeviceReport(nodes: await ref.watch(nodesProvider.future));
  for (final area in areas) {
    report = await area.report(ref, report);
  }
  return report;
});

final deviceReportingProvider = Provider<void>((ref) {
  ref.listen(deviceReportProvider, (_, next) {
    if (next case AsyncData(:final value)) {
      ref.read(hostLinkProvider).report(value);
    }
  });
});
