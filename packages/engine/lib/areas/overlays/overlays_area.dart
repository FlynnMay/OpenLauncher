import 'package:openlauncher_engine/areas/overlays/overlay_service.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_state.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/operations.dart';

final overlaysArea = Area(
  'overlays',
  operations: (ref) => [
    Operation(
      address: 'launcher://overlay/open',
      label: 'Open a node over the screen',
      args: const {
        'of': [],
        'dim': [],
        'blur': [],
        'modal': ['true', 'false'],
      },
      run: (call) => ref
          .read(overlayServiceProvider)
          .open(
            id: call.arg('of') ?? call.component,
            dim: call.optionalNumber('dim'),
            blur: call.optionalNumber('blur'),
            modal: call.optionalFlag('modal'),
          ),
    ),
    Operation(
      address: 'launcher://overlay/close',
      label: 'Close a node over the screen',
      args: const {'of': []},
      run: (call) => ref
          .read(overlayServiceProvider)
          .close(id: call.arg('of'), component: call.component),
    ),
  ],
  sources: {
    'launcher://overlays': (ref, watch) => {
      'count': ref.watch(overlaysProvider).length,
    },
  },
);
