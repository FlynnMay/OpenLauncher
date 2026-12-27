import 'package:http/http.dart' as http;

class NeedsPairing implements Exception {
  const NeedsPairing();

  @override
  String toString() => 'This device is not paired with the TV.';
}

class SessionClient extends http.BaseClient {
  SessionClient(this._inner, {this._onRefused}) : _token = null;

  SessionClient.withToken(String this._token)
    : _inner = http.Client(),
      _onRefused = null;

  final http.Client _inner;
  final void Function()? _onRefused;
  final String? _token;

  static const _cookie = 'openlauncher_session';

  static String? tokenIn(Map<String, String> headers) =>
      RegExp('$_cookie=([^;]+)')
          .firstMatch(headers['set-cookie'] ?? '')
          ?.group(1);

  static const headers = {'x-requested-with': 'openlauncher'};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.headers.addAll(headers);
    if (_token case final token?) request.headers['cookie'] = '$_cookie=$token';
    final response = await _inner.send(request);
    check(response.statusCode);
    return response;
  }

  void check(int status) {
    if (status != 401) return;
    _onRefused?.call();
    throw const NeedsPairing();
  }

  @override
  void close() => _inner.close();
}
