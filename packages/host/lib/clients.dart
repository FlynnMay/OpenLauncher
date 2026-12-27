import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_protocol/protocol.dart';

abstract interface class Client {
  Future<List<Node>> nodes();
  Future<DeviceReport> report();
  Future<String?> run(Step step);
}

class NoClient implements Client {
  const NoClient();

  @override
  Future<List<Node>> nodes() async => const [];

  @override
  Future<DeviceReport> report() async => const DeviceReport();

  @override
  Future<String?> run(Step step) =>
      throw Exception('No launcher is connected to this host');
}
