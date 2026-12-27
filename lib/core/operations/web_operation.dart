import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher/core/packs/packs.dart';

bool isWebAddress(String address) =>
    address.startsWith('http://') || address.startsWith('https://');

const webMethods = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

Operation webOperation(HostLink Function() host) => Operation(
  address: 'https://',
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
