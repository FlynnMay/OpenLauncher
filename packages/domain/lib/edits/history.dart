import 'package:openlauncher_domain/edits/edit.dart';
import 'package:openlauncher_domain/json/json_read.dart';

/// What each session can undo and redo, as the edits that do it.
class History {
  History({this.limit = 100});

  /// The history [toJson] wrote. A session whose edits cannot be read has
  /// nothing to undo.
  factory History.fromJson(Object? json, {int limit = 100}) {
    final history = History(limit: limit);
    for (final MapEntry(:key, :value) in jsonStringKeyed(json).entries) {
      final session = jsonObject(value);
      try {
        history._undo[key] = _editsIn(session['undo']);
        history._redo[key] = _editsIn(session['redo']);
      } on Object {
        history._undo.remove(key);
        history._redo.remove(key);
      }
    }
    return history;
  }

  static List<Edit> _editsIn(Object? json) => [
    if (json is List<Object?>)
      for (final edit in json) Edit.fromJson(edit),
  ];

  /// What each session can undo and redo, as JSON, oldest first.
  Map<String, Object?> toJson() => {
    for (final session in {..._undo.keys, ..._redo.keys})
      session: {
        'undo': [for (final edit in _undo[session] ?? []) edit.toJson()],
        'redo': [for (final edit in _redo[session] ?? []) edit.toJson()],
      },
  };

  final int limit;
  final _undo = <String, List<Edit>>{};
  final _redo = <String, List<Edit>>{};

  /// [session] changed the document; [undo] takes that back, and its redos go.
  void recordChange(String session, Edit undo) {
    _stack(_undo, session).add(undo);
    _redo.remove(session);
    if (_undo[session]!.length > limit) _undo[session]!.removeAt(0);
  }

  Edit? nextUndo(String session) => _undo[session]?.lastOrNull;

  /// The edit from [nextUndo] was run; [redo] puts back what it undid.
  void recordUndo(String session, Edit redo) {
    _undo[session]!.removeLast();
    _stack(_redo, session).add(redo);
  }

  Edit? nextRedo(String session) => _redo[session]?.lastOrNull;

  /// The edit from [nextRedo] was run; [undo] takes it back again.
  void recordRedo(String session, Edit undo) {
    _redo[session]!.removeLast();
    _stack(_undo, session).add(undo);
  }

  List<Edit> _stack(Map<String, List<Edit>> stacks, String session) =>
      stacks.putIfAbsent(session, () => []);
}
