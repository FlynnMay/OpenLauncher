import 'package:openlauncher_host/file_store.dart';
import 'package:openlauncher_host/routes/responses.dart';
import 'package:openlauncher_protocol/protocol.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

class FileRoutes implements ApiRoutes {
  FileRoutes(this._store);

  final FileStore _store;

  @override
  void addTo(Router router) {
    router
      ..get('/api/files/<fileId>', _serveUploadedFile)
      ..get('/api/files', _listUploadedFiles)
      ..post('/api/files', _keepUploadedFile)
      ..delete('/api/files', _deleteOneOrAllUnusedFiles);
  }

  Future<Response> _serveUploadedFile(Request request, String fileId) async =>
      serveImmutableFile(request, await _store.pathOf(fileId), 'No such file');

  Future<Response> _listUploadedFiles(Request request) async => jsonResponse({
    'files': [
      for (final file in await _store.list())
        {'id': file.id, 'bytes': file.bytes, 'used': file.used},
    ],
  });

  Future<Response> _keepUploadedFile(Request request) async {
    final use = FileUse.values.asNameMap()[request.url.queryParameters['as']];
    if (use == null) {
      throw const FormatException('"as" must be picture or wallpaper');
    }
    final id = await _store.add(request.read(), use);
    return jsonResponse({'id': id});
  }

  Future<Response> _deleteOneOrAllUnusedFiles(Request request) async {
    final id = request.url.queryParameters['id'];
    if (id == null) {
      return jsonResponse({'deleted': await _store.deleteUnused()});
    }
    await _store.delete(id);
    return emptyJsonResponse();
  }
}
