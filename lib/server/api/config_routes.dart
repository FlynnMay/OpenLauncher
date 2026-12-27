import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/server/api/api_responses.dart';
import 'package:openlauncher/server/media_store.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class ConfigRoutes implements ApiRoutes {
  ConfigRoutes(this._ref);

  final Ref _ref;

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
    final values = await _ref.read(mediaStoreProvider).withPaths(body);
    return revisionResponse(_change(request, (doc) => values.forEach(doc.set)));
  }

  Future<int> _change(Request request, void Function(Document doc) how) async {
    final edits = _ref.read(commandsProvider);
    final revision = await edits.change(
      await _ref.read(documentProvider.future),
      how,
      session: editingSessionOf(request),
    );
    return revision ?? edits.revision;
  }
}
