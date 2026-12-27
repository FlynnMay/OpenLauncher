import 'dart:async';

import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_host/editor_files.dart';
import 'package:openlauncher_host/file_store.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:openlauncher_host/routes/client_routes.dart';
import 'package:openlauncher_host/routes/config_routes.dart';
import 'package:openlauncher_host/routes/edit_routes.dart';
import 'package:openlauncher_host/routes/file_routes.dart';
import 'package:openlauncher_host/routes/node_routes.dart';
import 'package:openlauncher_host/routes/pack_routes.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:openlauncher_host/routes/state_routes.dart';
import 'package:openlauncher_host/state_publisher.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class HostApi {
  HostApi(this._host) {
    _heard = [
      _host.states.listen((_) => publish()),
      _host.edits.entries.listen(_publisher.publishEdit),
    ];
    unawaited(publish());
  }

  final Host _host;
  late final _publisher = StatePublisher(() => _host.edits.revision);
  late final List<StreamSubscription<void>> _heard;

  Future<Response> handle(Request request) async => _handler(request);

  bool _closed = false;

  Future<void> publish() async {
    try {
      final page = await _host.page();
      if (!_closed) _publisher.publish(page);
    } on Object catch (error, trace) {
      if (_closed) return;
      Zone.current.handleUncaughtError(error, trace);
    }
  }

  void close() {
    _closed = true;
    for (final heard in _heard) {
      unawaited(heard.cancel());
    }
    _publisher.close();
  }

  late final Router _router = () {
    final router = Router(
      notFoundHandler: (_) => errorResponse(404, 'Not found'),
    );
    for (final routes in <ApiRoutes>[
      StateRoutes(_host, _publisher),
      ClientRoutes(_host, _publisher),
      ConfigRoutes(_host),
      EditRoutes(_host),
      NodeRoutes(_host),
      FileRoutes(_host.files),
      PackRoutes(_host.packs),
    ]) {
      routes.addTo(router);
    }
    return router;
  }();

  late final Handler _handler = () {
    final api = const Pipeline()
        .addMiddleware(_host.auth.sessions)
        .addHandler(_routeAndReportRefusals);
    return const Pipeline()
        .addMiddleware(_host.auth.hostCheck)
        .addHandler(
          (request) =>
              request.method == 'GET' && EditorFiles.owns(request.url.path)
              ? EditorFiles.serve(request, _host.editorFiles)
              : api(request),
        );
  }();

  Future<Response> _routeAndReportRefusals(Request request) async {
    try {
      return await _router.call(request);
    } on FormatException catch (error) {
      return errorResponse(400, error.message);
    } on FileRefused catch (error) {
      return errorResponse(error.status, error.message);
    } on PackRefused catch (error) {
      return errorResponse(error.status, error.message);
    } on EditRefused catch (error) {
      return errorResponse(409, error.message);
    }
  }
}
