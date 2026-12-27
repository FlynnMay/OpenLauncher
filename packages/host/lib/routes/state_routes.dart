import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:openlauncher_host/state_publisher.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class StateRoutes implements ApiRoutes {
  StateRoutes(this._host, this._publisher);

  final Host _host;
  final StatePublisher _publisher;

  @override
  void addTo(Router router) {
    router
      ..get('/api/state', _readPage)
      ..get(
        '/api/events',
        (Request request) =>
            _publisher.serverSentEventsResponse(editingSessionOf(request)),
      );
  }

  Future<Response> _readPage(Request request) async =>
      jsonResponse(await _host.page());
}
