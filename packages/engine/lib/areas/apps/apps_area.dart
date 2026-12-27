import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/sources/source_endpoint.dart';

final appsArea = Area(
  'apps',
  operations: _operations,
  sources: {'os://apps': _apps},
);

final installedAppsProvider =
    AsyncNotifierProvider<Watched<List<InstalledApp>>, List<InstalledApp>>(
      () => Watched(
        (has) async => await has.apps?.listApps() ?? const [],
        (has) => has.apps?.appsChanged,
      ),
    );

const _package = {'package': <String>[]};

List<Operation> _operations(Ref ref) {
  Operation operation(
    String verb,
    String label,
    Future<void> Function(Apps apps, String package) run,
  ) => Operation(
    address: 'os://apps/$verb',
    label: label,
    args: _package,
    requiredArgs: const {'package'},
    run: (call) => run(ref.needed((has) => has.apps), call.required('package')),
  );

  return [
    operation(
      'launch',
      'Open an app',
      (apps, package) => apps.launchApp(package),
    ),
    operation(
      'info',
      "Open an app's info screen",
      (apps, package) => apps.openAppInfo(package),
    ),
    operation(
      'uninstall',
      'Uninstall an app',
      (apps, package) => apps.uninstallApp(package),
    ),
  ];
}

Future<Object?> _apps(Ref ref, bool watch) async => [
  for (final app in await readOrWatch(ref, installedAppsProvider.future, watch))
    {
      'package': app.packageName,
      'label': app.label,
      'icon': app.iconPath,
      'banner': app.isBanner,
    },
];
