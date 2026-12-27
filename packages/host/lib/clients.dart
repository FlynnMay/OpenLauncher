import 'dart:async';

import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_protocol/protocol.dart';

abstract interface class Client {
  Future<List<Node>> nodes();
  Future<DeviceReport> report();
  Future<String?> run(Step step);
}

class Clients implements Client {
  final _all = <String, Client>{};

  bool get isEmpty => _all.isEmpty;

  Client? operator [](String id) => _all[id];

  void operator []=(String id, Client client) => _all[id] = client;

  void remove(String id) => _all.remove(id);

  void clear() => _all.clear();

  @override
  Future<List<Node>> nodes() async {
    final byId = <String, Node>{};
    for (final client in _all.values.toList()) {
      for (final node in await client.nodes()) {
        byId.putIfAbsent(node.id, () => node);
      }
    }
    return [...byId.values];
  }

  @override
  Future<DeviceReport> report() async =>
      await _all.values.firstOrNull?.report() ?? const DeviceReport();

  @override
  Future<String?> run(Step step) =>
      _all.values.firstOrNull?.run(step) ??
      (throw const NoLauncher('No launcher is connected to this host'));
}

class NoLauncher implements Exception {
  const NoLauncher(this.message);

  final String message;

  @override
  String toString() => message;
}

class RemoteClient implements Client {
  RemoteClient(this._tell);

  static const _longestStep = Duration(seconds: 20);

  final void Function(int id, Step step) _tell;
  final _running = <int, Completer<String?>>{};
  int _steps = 0;
  DeviceReport reported = const DeviceReport();

  @override
  Future<List<Node>> nodes() async => reported.nodes;

  @override
  Future<DeviceReport> report() async => reported;

  @override
  Future<String?> run(Step step) {
    final id = ++_steps;
    final done = _running[id] = Completer<String?>();
    _tell(id, step);
    return done.future
        .timeout(
          _longestStep,
          onTimeout: () =>
              throw const NoLauncher('The launcher did not answer'),
        )
        .whenComplete(() => _running.remove(id));
  }

  void finished(int id, {String? message, String? error}) {
    final done = _running[id];
    if (done == null || done.isCompleted) return;
    error == null
        ? done.complete(message)
        : done.completeError(NoLauncher(error));
  }
}
