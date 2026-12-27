import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:path/path.dart' as p;

typedef Folder = Future<Directory> Function();

void hostLog(String message) => Zone.current.print(message);

class JsonFile {
  JsonFile(this._folder, this.name);

  final Folder _folder;
  final String name;
  Future<void> _writing = Future.value();

  Future<Object?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return decodeJson(await file.readAsString(), source: file.path);
    } on Object catch (error) {
      hostLog('$name unreadable, starting empty: $error');
      return null;
    }
  }

  Future<void> write(Object? json) {
    final text = jsonEncode(json);
    final write = _writing.then((_) async => replace(await _file(), text));
    _writing = write.catchError((Object _) {});
    return write;
  }

  static Future<void> replace(File file, String text) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(text, flush: true);
    await temporary.rename(file.path);
  }

  Future<File> _file() async => File(p.join((await _folder()).path, name));
}
