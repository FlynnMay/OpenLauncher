import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher/core/services/services.dart';

bool isWebAddress(String address) =>
    address.startsWith('http://') || address.startsWith('https://');

Operation webOperation(HttpService http) => Operation(
  address: 'https://',
  label: 'Make a web request',
  args: {
    'url': const [],
    'method': HttpService.methods,
    'auth': const [],
    'headers': const [],
    'body': const [],
  },
  requiredArgs: const {'url'},
  run: (run) => http.request(
    nodeId: run.nodeId,
    method: (run.arg('method') ?? 'GET').toUpperCase(),
    url: run.required('url'),
    auth: run.arg('auth'),
    headers: _headersOf(run.args['headers']),
    body: run.args['body'],
  ),
);

Map<String, String> _headersOf(Object? headers) => {
  if (headers is Map)
    for (final MapEntry(:key, :value) in headers.entries) '$key': '$value',
};
