import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class NodeRoutes implements ApiRoutes {
  NodeRoutes(this._host);

  final Host _host;

  @override
  void addTo(Router router) {
    router
      ..get('/api/icon', _nodePicture)
      ..get('/api/playing/art', _nowPlayingCover)
      ..get('/api/fetch', _sourceValueFetchedByHost)
      ..delete('/api/fetch', _forgetSourceValue)
      ..post('/api/send', _sendForClient)
      ..post('/api/act', _runStep);
  }

  Future<Response> _nodePicture(Request request) async {
    final node = await _existingNode(request);
    if (node == null) return errorResponse(404, 'Unknown node');
    final path = node.data[NodePicture.icon] as String?;
    if (path != null &&
        path.startsWith('<') &&
        node.data[NodePicture.shape] == NodePicture.lineArt) {
      return svgResponse(path);
    }
    return serveImmutableFile(request, path, 'No icon');
  }

  Future<Response> _nowPlayingCover(Request request) async {
    final id = request.url.queryParameters['id'];
    final path = (await _host.clients.report()).cover;
    return serveImmutableFile(
      request,
      path == null || p.basename(path) != id ? null : path,
      'No cover',
    );
  }

  Future<Response> _sourceValueFetchedByHost(Request request) async {
    final at = await _host.sourceAt(request.url.queryParameters['id']);
    if (at == null || at.source.answeredHere) {
      return errorResponse(404, 'No such fetch');
    }
    try {
      final value = await _host.packs.fetch(at);
      return jsonResponse({'value': value});
    } on Exception catch (error) {
      return errorResponse(502, 'The TV could not get that: $error');
    }
  }

  Future<Response> _forgetSourceValue(Request request) async {
    final at = await _host.sourceAt(request.url.queryParameters['id']);
    if (at != null && !at.source.answeredHere) await _host.packs.forget(at);
    return emptyJsonResponse();
  }

  Future<Response> _sendForClient(Request request) async {
    final body = await readJsonObject(request);
    try {
      await _host.packs.send(
        body['pack'] as String?,
        method: '${body['method'] ?? 'GET'}'.toUpperCase(),
        url: '${body['url'] ?? ''}',
        auth: body['auth'] as String?,
        headers: jsonStringKeyed(body['headers'])
            .map((key, value) => MapEntry(key, '$value')),
        body: body['body'],
      );
      return emptyJsonResponse();
    } on FormatException {
      rethrow;
    } on Exception catch (error) {
      return errorResponse(502, 'The TV could not do that: $error');
    }
  }

  Future<Response> _runStep(Request request) async {
    final step = Step.fromJson(await readJsonObject(request));
    if (step == null) {
      throw const FormatException(
        '"do" must name an action, or "run" an address',
      );
    }
    try {
      return jsonResponse({'message': await _host.clients.run(step)});
    } on ImproperStep {
      rethrow;
    } on Exception catch (error) {
      return errorResponse(502, 'The TV could not do that: $error');
    }
  }

  Future<Node?> _existingNode(Request request) async =>
      (await _host.clients.nodes()).byId(request.url.queryParameters['id']);
}
