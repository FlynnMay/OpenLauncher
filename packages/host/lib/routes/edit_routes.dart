import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class EditRoutes implements ApiRoutes {
  EditRoutes(this._host);

  final Host _host;

  @override
  void addTo(Router router) {
    router
      ..post('/api/edits', _runEdit)
      ..post('/api/edits/undo', _undo)
      ..post('/api/edits/redo', _redo)
      ..get('/api/edits/log', _editsAfterRevision);
  }

  Future<Response> _runEdit(Request request) async {
    final body = await readJsonObject(request);
    final edit = await _withFilePaths(Edit.fromJson(body));
    return revisionResponse(
      _host.edits.run(
        edit,
        session: editingSessionOf(request),
        basedOn: body['basedOn'] as int?,
      ),
    );
  }

  Future<Response> _undo(Request request) =>
      revisionResponse(_host.edits.undo(session: editingSessionOf(request)));

  Future<Response> _redo(Request request) =>
      revisionResponse(_host.edits.redo(session: editingSessionOf(request)));

  Future<Response> _editsAfterRevision(Request request) async {
    final after = int.tryParse(request.url.queryParameters['after'] ?? '');
    if (after == null) throw const FormatException('"after" must be a number');
    final entries = _host.edits.entriesAfter(after);
    return jsonResponse({
      'entries': ?entries?.map((entry) => entry.toJson()).toList(),
    });
  }

  Future<Edit> _withFilePaths(Edit edit) async =>
      Edit([for (final one in edit.sliceEdits) await _sliceWithPaths(one)]);

  Future<SliceEdit> _sliceWithPaths(SliceEdit edit) async => SliceEdit(
    edit.address,
    [for (final op in edit.ops) await _opWithPaths(edit.address, op)],
  );

  Future<SliceOp> _opWithPaths(EditAddress address, SliceOp op) async {
    if (address is! DocumentAddress) return op;
    final media = _host.files;
    switch (op) {
      case SetSetting(:final key, :final value)
          when LauncherConfig.fileKeys.contains(key):
        return SetSetting(key, (await media.withPaths({key: value}))[key]);
      case SetEntry(:final key, :final entry, :final value)
          when LauncherConfig.fileKeys.contains(key) && value != null:
        final paths = await media.withPaths({
          key: {entry: value},
        });
        return SetEntry(key, entry, (paths[key] as Map?)?[entry]);
      default:
        return op;
    }
  }
}
