import 'dart:async';

import 'package:openlauncher_domain/json/json_read.dart';

enum EditCause { run, undo, redo }

class EditLogEntry {
  const EditLogEntry({
    required this.revision,
    required this.session,
    required this.cause,
    required this.edit,
  });

  factory EditLogEntry.fromJson(Json json) => EditLogEntry(
    revision: jsonRequired<int>(json, 'revision'),
    session: jsonRequired<String>(json, 'session'),
    cause: jsonNamed(EditCause.values, json['cause'] as String?, EditCause.run),
    edit: jsonObject(json['edit']),
  );

  final int revision;

  final String session;

  final EditCause cause;

  final Map<String, Object?> edit;

  Map<String, Object?> toJson() => {
    'revision': revision,
    'session': session,
    'cause': cause.name,
    'edit': edit,
  };
}

class EditLog {
  EditLog({this.limit = 200});

  final int limit;
  final _entries = <EditLogEntry>[];
  final _added = StreamController<EditLogEntry>.broadcast(sync: true);
  var _revision = 0;

  int get revision => _revision;

  Stream<EditLogEntry> get added => _added.stream;

  EditLogEntry record({
    required String session,
    required EditCause cause,
    required Map<String, Object?> edit,
  }) {
    final entry = EditLogEntry(
      revision: ++_revision,
      session: session,
      cause: cause,
      edit: edit,
    );
    _entries.add(entry);
    if (_entries.length > limit) _entries.removeAt(0);
    _added.add(entry);
    return entry;
  }

  List<EditLogEntry>? after(int revision) {
    final oldestKept = _entries.firstOrNull?.revision ?? _revision + 1;
    if (revision < oldestKept - 1) return null;
    return [
      for (final entry in _entries)
        if (entry.revision > revision) entry,
    ];
  }

  void close() => _added.close();
}
