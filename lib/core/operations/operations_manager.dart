import 'package:openlauncher/core/operations/operation.dart';

abstract class OperationsManager {
  String get area;

  List<Operation> get operations;

  Operation operation(
    String verb, {
    required String label,
    required Future<String?> Function(OperationRun run) run,
    Map<String, List<String>> args = const {},
    Set<String> requiredArgs = const {},
  }) => Operation(
    address: '$area/$verb',
    label: label,
    run: run,
    args: args,
    requiredArgs: requiredArgs,
  );
}
