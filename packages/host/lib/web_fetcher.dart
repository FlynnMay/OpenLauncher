import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:openlauncher_domain/sources/source.dart';

typedef Fetch = Future<Object?> Function(WebFetch fetch);

class WebFetcher {
  WebFetcher({http.Client? client, Fetch? fetch})
    : _client = client ?? http.Client() {
    _fetch = fetch ?? _fetchFromWeb;
  }

  static const maxBytes = 512 * 1024;
  static const _longest = Duration(seconds: 15);
  static const _mostKept = 256;

  final http.Client _client;
  late final Fetch _fetch;
  final _kept = <WebFetch, ({DateTime at, Future<Object?> answer})>{};

  Future<Object?> fetch(WebFetch fetch) {
    final kept = _kept[fetch];
    if (kept != null &&
        clock.now().difference(kept.at) < Duration(seconds: fetch.every)) {
      return kept.answer;
    }
    if (_kept.length >= _mostKept) _kept.clear();
    final answer = _fetch(fetch);
    _kept[fetch] = (at: clock.now(), answer: answer);
    answer.then(
      (_) {},
      onError: (_) {
        _kept.remove(fetch);
      },
    );
    return answer;
  }

  void forget(WebFetch fetch) => _kept.remove(fetch);

  Future<Object?> fetchOnce(WebFetch fetch) => _fetch(fetch);

  Future<void> send(
    String method,
    Uri address, {
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    final request = http.Request(method, address)
      ..headers.addAll({
        if (body != null && body is! String) 'content-type': 'application/json',
        ...headers,
      });
    if (body != null) request.body = body is String ? body : jsonEncode(body);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(_longest),
    );
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw http.ClientException('Status ${response.statusCode}', address);
    }
  }

  void close() => _client.close();

  Future<Object?> _fetchFromWeb(WebFetch fetch) =>
      _answerOf(fetch).timeout(_longest);

  Future<Object?> _answerOf(WebFetch fetch) async {
    final address = fetch.address;
    final request = http.Request(fetch.method, address)
      ..headers.addAll({
        'accept': 'application/json',
        if (fetch.body != null) 'content-type': 'application/json',
        ...fetch.headers,
      });
    if (fetch.body case final body?) request.body = body;
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode != 200) {
      throw http.ClientException('Status ${response.statusCode}', address);
    }
    if (response.bodyBytes.length > maxBytes) {
      throw http.ClientException('Too much to take in', address);
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    try {
      return await Isolate.run(() => decodeJson(body, source: 'fetch reply'));
    } on FormatException {
      return body.trim();
    }
  }
}
