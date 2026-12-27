import 'package:openlauncher_engine/areas/updates/update_controller.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/operations.dart';

final updatesArea = Area(
  'updates',
  operations: (ref) => [
    Operation(
      address: 'launcher://updates/check',
      label: 'Check for an update of the launcher',
      run: (call) => ref.read(updateControllerProvider.notifier).check(),
    ),
    Operation(
      address: 'launcher://updates/install',
      label: 'Install the latest update of the launcher',
      run: (call) => ref.read(updateControllerProvider.notifier).install(),
    ),
  ],
  sources: {
    'launcher://updates': (ref, watch) {
      final update = ref.watch(updateStateProvider);
      return {
        'text': update.current,
        'current': update.current,
        'latest': update.latest,
        'available': update.available,
        'status': update.status.name,
        'progress': update.progress,
        'notes': update.notes,
        'error': update.error,
      };
    },
  },
  running: [updateScheduleProvider],
  report: (ref, report) =>
      report.copyWith(update: ref.watch(updateStateProvider).toJson()),
);
