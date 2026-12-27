import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:openlauncher/core/packs/pack_secrets.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/sources/pack_values.dart';
import 'package:openlauncher_domain/sources/source.dart';

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

class HttpService {
  HttpService(this._ref);

  final Ref _ref;

  static const methods = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

  Future<String?> request({
    required String? nodeId,
    required String method,
    required String url,
    String? auth,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    final address = WebFetch.addressOf(url);
    if (address == null) throw FormatException('"$url" is not a web address');
    final request = http.Request(method, address)
      ..headers.addAll({
        if (body != null && body is! String) 'content-type': 'application/json',
        ...headers,
        ...await _signature(Packs.idIn(nodeId), auth, address),
      });
    if (body != null) request.body = body is String ? body : jsonEncode(body);
    final response = await http.Response.fromStream(
      await _ref
          .read(httpClientProvider)
          .send(request)
          .timeout(const Duration(seconds: 15)),
    );
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw http.ClientException('Status ${response.statusCode}', address);
    }
    return null;
  }

  Future<Map<String, String>> _signature(
    String? packId,
    String? auth,
    Uri address,
  ) async {
    if (auth == null || auth.isEmpty) return const {};
    final pack = (await _ref.read(packsProvider.future)).find(packId);
    if (pack == null || !pack.auth.containsKey(auth)) {
      throw FormatException('${packId ?? 'This'} has no auth "$auth"');
    }
    final secrets = await _ref.read(packSecretsProvider.future);
    return pack.headersFor(
          auth,
          address,
          values: await valuesOfPack(_ref, packId),
          secrets: secrets[packId] ?? const {},
        ) ??
        (throw FormatException('"$auth" will not sign a request to $address'));
  }
}

final httpServiceProvider = Provider<HttpService>(HttpService.new);
