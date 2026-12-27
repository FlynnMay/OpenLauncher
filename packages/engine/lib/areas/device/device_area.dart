import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/operations.dart';

export 'package:openlauncher_capabilities/device.dart' show Access;

final deviceArea = Area(
  'device',
  operations: (ref) => [
    Operation(
      address: 'os://device/access',
      label: "Allow or withdraw a permission in the TV's settings",
      args: {
        'access': [for (final access in Access.values) access.name],
      },
      requiredArgs: const {'access'},
      run: (call) =>
          _changeAccess(ref, Access.values.byName(call.required('access'))),
    ),
    Operation(
      address: 'os://device/settings',
      label: "Open the TV's settings",
      run: (call) => ref.needed((has) => has.device).openTvSettings(),
    ),
  ],
  running: [_recheckProvider],
  report: (ref, report) async => report.copyWith(
    access: {
      for (final access in Access.values)
        access.name: await ref.watch(accessProvider(access).future),
    },
  ),
);

final accessProvider = FutureProvider.family<bool, Access>((ref, access) async {
  final observed = await ref.watch(observedReportProvider.future);
  if (observed != null) return observed.access[access.name] ?? true;
  final device = ref.watch(capabilitiesProvider).device;
  return device == null || await device.hasAccess(access);
});

final _recheckProvider = Provider<void>((ref) {
  final listener = AppLifecycleListener(
    onResume: () => ref.invalidate(accessProvider),
  );
  ref.onDispose(listener.dispose);
});

Future<String?> _changeAccess(Ref ref, Access access) async {
  try {
    await ref.needed((has) => has.device).changeAccess(access);
  } on NoSuchScreen {
    return 'This TV has no screen for it\n'
        'It can be allowed from a computer instead. The OpenLauncher '
        'README says how.';
  }
  ref.invalidate(accessProvider(access));
  return null;
}
