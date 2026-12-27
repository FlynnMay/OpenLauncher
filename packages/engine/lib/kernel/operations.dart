import 'dart:math';

import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';

abstract interface class ActionScreen {
  Future<void> openSettings();
}

class BadArguments extends FormatException {
  const BadArguments(super.message);
}

typedef FollowUp = ({String address, Map<String, Object?> args});

class OperationRun {
  const OperationRun(
    this.args, {
    this.screen,
    this.held = false,
    this.component,
    this.nodeId,
    this.followUps = const [],
  });

  final Map<String, Object?> args;
  final ActionScreen? screen;
  final bool held;

  final String? component;

  final String? nodeId;

  final List<FollowUp> followUps;

  String? arg(String key) => switch (args[key]) {
    final String value => value,
    _ => null,
  };

  String required(String key) => '${args[key]}';

  double? optionalNumber(String key) =>
      args.containsKey(key) ? number(key) : null;

  bool? optionalFlag(String key) => switch (args[key]) {
    true || 'true' => true,
    false || 'false' => false,
    _ => null,
  };

  double number(String key) => switch (args[key]) {
    final num number => number.toDouble(),
    final String text => double.tryParse(text) ?? 0,
    _ => 0,
  };
}

class Operation {
  const Operation({
    required this.address,
    required this.label,
    required this._run,
    this.args = const {},
    this.requiredArgs = const {},
  });

  static const device = 'os://', launcher = 'launcher://';

  final String address;

  final String label;

  final Map<String, List<String>> args;

  final Set<String> requiredArgs;

  final Future<Object?> Function(OperationRun run) _run;

  String get area => areaOf(address);

  static String areaOf(String address) => address.substring(
    0,
    max(address.indexOf('://') + 3, address.lastIndexOf('/')),
  );

  bool get onDevice => address.startsWith(device);

  Future<String?> run(OperationRun run) async {
    _check(run.args);
    return switch (await _run(run)) {
      final String message => message,
      _ => null,
    };
  }

  void _check(Map<String, Object?> given) {
    for (final name in requiredArgs) {
      if (_isBlank(given[name])) throw BadArguments('$name was not given');
    }
    for (final MapEntry(key: name, value: allowed) in args.entries) {
      final value = given[name];
      if (allowed.isEmpty || _isBlank(value)) continue;
      if (!allowed.contains('$value')) {
        throw BadArguments(
          '"$value" is not a $name; use ${allowed.join(', ')}',
        );
      }
    }
  }

  static bool _isBlank(Object? value) => value == null || value == '';
}

bool isWebAddress(String address) =>
    address.startsWith('http://') || address.startsWith('https://');

const webAddress = 'https://';

const webMethods = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

Operation webOperation(HostLink Function() host) => Operation(
  address: webAddress,
  label: 'Make a web request',
  args: {
    'url': const [],
    'method': webMethods,
    'auth': const [],
    'headers': const [],
    'body': const [],
  },
  requiredArgs: const {'url'},
  run: (run) async {
    await host().send(
      Packs.idIn(run.nodeId),
      method: (run.arg('method') ?? 'GET').toUpperCase(),
      url: run.required('url'),
      auth: run.arg('auth'),
      headers: _headersOf(run.args['headers']),
      body: run.args['body'],
    );
    return null;
  },
);

Map<String, String> _headersOf(Object? headers) => {
  if (headers is Map)
    for (final MapEntry(:key, :value) in headers.entries) '$key': '$value',
};

class Operations {
  Operations(Iterable<Operation> operations) {
    for (final operation in operations) {
      if (_byAddress.containsKey(operation.address)) {
        throw StateError('Two operations are at "${operation.address}"');
      }
      _byAddress[operation.address] = operation;
    }
  }

  final _byAddress = <String, Operation>{};

  Operation? operator [](String address) =>
      _byAddress[isWebAddress(address) ? webAddress : address];

  Iterable<Operation> get all =>
      _byAddress.values.where((operation) => operation.address != webAddress);

  Iterable<String> get groups => {for (final operation in all) operation.area};

  List<Operation> inGroup(String group) => [
    for (final operation in all)
      if (operation.area == group) operation,
  ];
}
