import 'dart:io';
import 'dart:typed_data';

import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_host/file_store.dart';
import 'package:openlauncher_host/json_file.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:openlauncher_protocol/protocol.dart';
import 'package:path/path.dart' as p;

class ClientPictures {
  ClientPictures(this._folder, this._packs, this._files);

  static const maxBytes = 8 * 1024 * 1024;
  static final _name = RegExp(r'^[a-f0-9]{40}$');

  final Folder _folder;
  final PackStore _packs;
  final FileStore _files;

  Future<List<String>> missingIn(DeviceReport report) async => [
    for (final name in report.uploads)
      if (await _pathOf(name) == null) name,
  ];

  Future<void> keep(String name, Stream<List<int>> body) async {
    if (!_name.hasMatch(name)) {
      throw const FormatException('Not a picture name');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in body) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        throw const FileRefused(413, 'Picture too large');
      }
    }
    final data = bytes.takeBytes();
    final extension =
        sniffImageExtension(data) ??
        (throw const FileRefused(415, 'Not a picture'));
    final folder = await _folder();
    await folder.create(recursive: true);
    await File(p.join(folder.path, '$name.$extension')).writeAsBytes(data);
  }

  Future<DeviceReport> onDisk(DeviceReport report) async {
    final paths = <String, String?>{};
    for (final picture in report.pictures) {
      paths[picture] = await _resolved(picture);
    }
    return report.withPictures(
      icon: (_, picture) => paths[picture],
      cover: (picture) => paths[picture],
    );
  }

  Future<String?> _resolved(String picture) async {
    if (DeviceReport.uploadName(picture) case final name?) {
      return _pathOf(name);
    }
    if (NodePicture.isInPack(picture)) return _packs.pictureAt(picture);
    if (NodePicture.fileId(picture) case final id?) return _files.pathOf(id);
    return picture.startsWith('<') ? picture : null;
  }

  Future<String?> _pathOf(String name) async {
    if (!_name.hasMatch(name)) return null;
    final folder = await _folder();
    for (final extension in imageExtensions) {
      final file = File(p.join(folder.path, '$name.$extension'));
      if (await file.exists()) return file.path;
    }
    return null;
  }
}
