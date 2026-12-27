import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class ConfigRoutes implements ApiRoutes {
  ConfigRoutes(this._host);

  final Host _host;

  @override
  void addTo(Router router) {
    router
      ..put('/api/layout', _replaceLayout)
      ..delete('/api/layout', _resetLayoutToStarting)
      ..put('/api/config', _setSettings);
  }

  Future<Response> _replaceLayout(Request request) async {
    final layout = Layout.fromJson(await readJsonObject(request));
    return revisionResponse(
      _change(request, (doc) => doc.replaceLayout(layout)),
    );
  }

  Future<Response> _resetLayoutToStarting(Request request) =>
      revisionResponse(_change(request, (doc) => doc.resetLayout()));

  Future<Response> _setSettings(Request request) async {
    final body = await readJsonObject(request);
    if (LauncherConfig.settingsValidationError(body) case final reason?) {
      throw FormatException(reason);
    }
    final values = await _host.files.withPaths(body);
    return revisionResponse(_change(request, (doc) => values.forEach(doc.set)));
  }

  Future<int> _change(Request request, void Function(Document doc) how) =>
      _host.edits.change(how, session: editingSessionOf(request));
}
