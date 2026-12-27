import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

class FileProxy {
  FileProxy._(this._server, this._client, this._host, this._secret) {
    _server.listen(_serve);
  }

  static Future<FileProxy> start(http.Client client, Uri host) async {
    final random = Random.secure();
    final secret = List.generate(
      24,
      (_) => random.nextInt(36).toRadixString(36),
    ).join();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return FileProxy._(server, client, host, secret);
  }

  static const _served = ['/api/files/', '/api/packs/'];
  static const _passed = ['range', 'if-none-match', 'if-modified-since'];

  final HttpServer _server;
  final http.Client _client;
  final Uri _host;
  final String _secret;

  Uri get base => Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: _server.port,
    path: '/$_secret/',
  );

  String at(String path) => '${base.replace(path: '/$_secret$path')}';

  String? pathOf(String url) {
    final start = '${base.replace(path: '/$_secret')}';
    return url.startsWith('$start/') ? url.substring(start.length) : null;
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _serve(HttpRequest request) async {
    final path = request.uri.path;
    final asked = path.startsWith('/$_secret/')
        ? path.substring(_secret.length + 1)
        : '';
    final response = request.response;
    if (request.method != 'GET' || !_served.any(asked.startsWith)) {
      response.statusCode = HttpStatus.notFound;
      return response.close();
    }
    try {
      final onward = http.Request('GET', _host.resolve(asked));
      for (final name in _passed) {
        if (request.headers.value(name) case final value?) {
          onward.headers[name] = value;
        }
      }
      final answer = await _client.send(onward);
      response.statusCode = answer.statusCode;
      answer.headers.forEach((name, value) {
        if (name != 'transfer-encoding') response.headers.set(name, value);
      });
      await response.addStream(answer.stream);
    } on Object {
      response.statusCode = HttpStatus.badGateway;
    }
    await response.close();
  }
}
