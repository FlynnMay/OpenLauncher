import 'dart:convert';

import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:shelf/shelf.dart';

abstract final class EditorFiles {
  static const _api = 'api';

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'json': 'application/json',
    'wasm': 'application/wasm',
    'png': 'image/png',
    'ttf': 'font/ttf',
    'otf': 'font/otf',
  };

  static bool owns(String path) => path != _api && !path.startsWith('$_api/');

  static Future<Response> serve(Request request, Bundle files) async {
    final path = request.url.path;
    final file = path.isEmpty ? 'index.html' : path;
    final version = await files('version');
    final data = await files(file.replaceAll('/', '__'));
    if (version == null || data == null) return Response.notFound('Not found');
    final tag = '"${utf8.decode(version).trim()}"';
    final headers = {'etag': tag, 'cache-control': 'no-cache'};
    if (request.headers['if-none-match'] == tag) {
      return Response.notModified(headers: headers);
    }
    return Response.ok(
      data,
      headers: {
        ...headers,
        'content-type':
            _types[file.split('.').last] ?? 'application/octet-stream',
        'content-encoding': 'gzip',
      },
    );
  }
}
