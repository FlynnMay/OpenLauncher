import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher/core/operations/operations_manager.dart';
import 'package:openlauncher/core/sources/source_rows.dart';

class SourceOperationsManager extends OperationsManager {
  SourceOperationsManager(this._ref);

  final Ref _ref;

  @override
  String get area => 'launcher://sources';

  @override
  late final List<Operation> operations = [
    operation(
      'fetch',
      label: 'Fetch a source again',
      args: {'source': const []},
      requiredArgs: const {'source'},
      run: (run) async {
        await fetchSourceAgain(_ref, run.nodeId, run.required('source'));
        return null;
      },
    ),
  ];
}
