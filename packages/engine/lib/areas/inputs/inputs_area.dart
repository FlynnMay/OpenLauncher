import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/sources/source_endpoint.dart';

final inputsArea = Area(
  'inputs',
  operations: (ref) => [
    Operation(
      address: 'os://inputs/switch',
      label: 'Switch to a TV input',
      args: const {'input': []},
      requiredArgs: const {'input'},
      run: (call) =>
          ref.needed((has) => has.inputs).switchToInput(call.required('input')),
    ),
  ],
  sources: {'os://inputs': _inputs},
);

final tvInputsProvider =
    AsyncNotifierProvider<Watched<List<TvInput>>, List<TvInput>>(
      () => Watched(
        (has) async => await has.inputs?.listInputs() ?? const [],
        (has) => has.inputs?.inputsChanged,
      ),
    );

Future<Object?> _inputs(Ref ref, bool watch) async => [
  for (final input in await readOrWatch(ref, tvInputsProvider.future, watch))
    {'id': input.id, 'label': input.label, 'type': input.type.name},
];
