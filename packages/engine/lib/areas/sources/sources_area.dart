import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/sources/source_rows.dart';

final sourcesArea = Area(
  'sources',
  operations: (ref) => [
    Operation(
      address: 'launcher://sources/fetch',
      label: 'Fetch a source again',
      args: const {'source': []},
      requiredArgs: const {'source'},
      run: (call) =>
          fetchSourceAgain(ref, call.nodeId, call.required('source')),
    ),
  ],
);
