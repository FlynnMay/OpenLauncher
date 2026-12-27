import 'package:openlauncher_engine/areas/screens/layout_service.dart';
import 'package:openlauncher_engine/areas/screens/screen_service.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/operations.dart';

final screensArea = Area(
  'screens',
  operations: (ref) => [
    ..._screenOperations(() => ref.read(screenServiceProvider)),
    ..._layoutOperations(() => ref.read(layoutServiceProvider)),
    Operation(
      address: 'launcher://settings/open',
      label: "Open the launcher's settings",
      run: (call) async => call.screen?.openSettings(),
    ),
  ],
);

List<Operation> _screenOperations(ScreenService Function() screens) => [
  Operation(
    address: 'launcher://screen/open',
    label: 'Show a screen',
    args: const {'id': []},
    requiredArgs: const {'id'},
    run: (call) => screens().open(call.required('id')),
  ),
  Operation(
    address: 'launcher://screen/back',
    label: 'Show the screen before',
    run: (call) async => screens().back(),
  ),
  Operation(
    address: 'launcher://screen/add',
    label: 'Add an empty screen',
    args: const {'id': [], 'name': []},
    run: (call) =>
        screens().add(id: call.arg('id'), name: call.arg('name') ?? ''),
  ),
  Operation(
    address: 'launcher://screen/remove',
    label: 'Remove a screen',
    args: const {'id': []},
    run: (call) => screens().remove(id: call.arg('id')),
  ),
  Operation(
    address: 'launcher://screen/rename',
    label: 'Rename a screen',
    args: const {'id': [], 'name': []},
    run: (call) =>
        screens().rename(id: call.arg('id'), name: call.arg('name') ?? ''),
  ),
  Operation(
    address: 'launcher://screen/duplicate',
    label: 'Copy a screen',
    args: const {'id': []},
    run: (call) => screens().duplicate(id: call.arg('id')),
  ),
  Operation(
    address: 'launcher://screen/startup',
    label: 'Set which screen the launcher opens on',
    args: const {
      'id': [],
      'remember': ['true', 'false'],
    },
    run: (call) => screens().startup(
      id: call.arg('id'),
      remember: call.optionalFlag('remember'),
    ),
  ),
];

List<Operation> _layoutOperations(LayoutService Function() layout) => [
  Operation(
    address: 'launcher://layout/add',
    label: 'Add a node to a screen',
    args: const {'screen': [], 'what': [], 'to': []},
    requiredArgs: const {'screen', 'what'},
    run: (call) => layout().add(
      screen: call.required('screen'),
      what: call.required('what'),
      to: call.arg('to'),
    ),
  ),
  Operation(
    address: 'launcher://layout/remove',
    label: 'Remove a node from a screen',
    args: const {'screen': [], 'what': []},
    requiredArgs: const {'what'},
    run: (call) => layout().remove(
      what: call.required('what'),
      screen: call.arg('screen'),
    ),
  ),
];
