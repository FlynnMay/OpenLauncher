import 'package:openlauncher_host/clients.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:openlauncher_host/state_publisher.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class ClientRoutes implements ApiRoutes {
  ClientRoutes(this._host, this._publisher);

  final Host _host;
  final StatePublisher _publisher;

  @override
  void addTo(Router router) {
    router
      ..put('/api/client', _takeReport)
      ..put('/api/client/picture', _keepPicture)
      ..post('/api/client/step', _stepFinished);
  }

  Future<Response> _takeReport(Request request) async {
    final report = DeviceReport.fromJson(await readJsonObject(request));
    final missing = await _host.pictures.missingIn(report);
    if (missing.isEmpty) {
      _clientOf(request).reported = await _host.pictures.onDisk(report);
      await _host.clientChanged();
    }
    return jsonResponse({'missing': missing});
  }

  Future<Response> _keepPicture(Request request) async {
    await _host.pictures.keep(
      request.url.queryParameters['name'] ?? '',
      request.read(),
    );
    return emptyJsonResponse();
  }

  Future<Response> _stepFinished(Request request) async {
    final body = await readJsonObject(request);
    _clientOf(request).finished(
      body['id'] as int,
      message: body['message'] as String?,
      error: body['error'] as String?,
    );
    return emptyJsonResponse();
  }

  RemoteClient _clientOf(Request request) {
    final session = editingSessionOf(request);
    if (_host.clients[session] case final RemoteClient client) return client;
    final client = RemoteClient(
      (id, step) => _publisher.publishStep(session, id, step),
    );
    _host.clients[session] = client;
    return client;
  }
}
