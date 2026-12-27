import 'dart:async';
import 'dart:convert';

import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/nodes/overrides.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_host/history_store.dart';
import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/json_file.dart';

const launcherSession = 'launcher';

class EditRunner {
  EditRunner(this._host, this._store);

  final Host _host;
  final HistoryStore _store;
  var _history = History();
  final _log = EditLog();
  Future<void> _queue = Future.value();

  late final Future<void> _restored = _restoreHistory();

  Future<void> _restoreHistory() async {
    try {
      _history = History.fromJson(await _store.load());
    } on Object catch (error) {
      hostLog('Starting without the undo history: $error');
    }
  }

  Future<void> _saveHistory() async {
    try {
      await _store.save(_history.toJson());
    } on Object catch (error) {
      hostLog('Could not keep the undo history: $error');
    }
  }

  Future<int> run(
    Edit edit, {
    String session = launcherSession,
    int? basedOn,
  }) => _inTurn(() async {
    if (basedOn != null) _refuseIfOthersChangedSince(basedOn, session, edit);
    _history.recordChange(session, await _applyAndSaveReturningUndo(edit));
    return _logged(session, EditCause.run, edit);
  });

  Future<int> change(
    void Function(Document doc) how, {
    String session = launcherSession,
  }) async {
    final document = await _host.document();
    how(document);
    final edit = document.edit;
    return edit.isEmpty ? revision : run(edit, session: session);
  }

  Future<int> undo({String session = launcherSession}) => _inTurn(() async {
    final edit =
        _history.nextUndo(session) ?? (throw const EditRefused(_noUndo));
    _history.recordUndo(session, await _applyAndSaveReturningUndo(edit));
    return _logged(session, EditCause.undo, edit);
  });

  Future<int> redo({String session = launcherSession}) => _inTurn(() async {
    final edit =
        _history.nextRedo(session) ?? (throw const EditRefused(_noRedo));
    _history.recordRedo(session, await _applyAndSaveReturningUndo(edit));
    return _logged(session, EditCause.redo, edit);
  });

  void _refuseIfOthersChangedSince(int revision, String session, Edit edit) {
    final since = _log.after(revision);
    if (since == null ||
        since.any(
          (entry) =>
              entry.session != session &&
              areasOverlap(edit.areas, _areasOf(entry)),
        )) {
      throw const EditRefused(staleView);
    }
  }

  static Set<String> _areasOf(EditLogEntry entry) {
    try {
      return Edit.fromJson(entry.edit).areas;
    } on Object {
      return const {everywhere};
    }
  }

  static const staleView =
      'Someone else changed this. It has been reloaded; try again.';

  int get revision => _log.revision;

  void close() => _log.close();

  Stream<EditLogEntry> get entries => _log.added;

  List<EditLogEntry>? entriesAfter(int revision) => _log.after(revision);

  int _logged(String session, EditCause cause, Edit edit) =>
      _log.record(session: session, cause: cause, edit: edit.toJson()).revision;

  static const _noUndo = 'There is nothing to undo.';
  static const _noRedo = 'There is nothing to redo.';

  Future<Edit> _applyAndSaveReturningUndo(Edit edit) async {
    final before = await _host.document();
    final after = edit.applyTo(before);
    final back = edit.undoing(before);
    final changed = _changedSettings(before, after);
    if (LauncherConfig.settingsValidationError(changed) case final reason?) {
      throw EditRefused(reason);
    }
    if (changed.containsKey(Document.overridesKey)) {
      (await _host.packs.all()).checkOverrides(
        Overrides.fromJson(changed[Document.overridesKey]),
        saved: Overrides.fromJson(before.settings[Document.overridesKey]),
      );
    }
    final config = await _host.config();
    final reset = before.layoutIsTheUsers && !after.layoutIsTheUsers;
    final layout = reset ? await _host.startingLayout() : after.layout;
    await _host.keep(
      identical(after.layout, before.layout) && !reset
          ? config.patched(changed)
          : config
                .patched(changed)
                .copyWith(layout: layout.normalised(), ownLayout: !reset),
    );
    return back;
  }

  static Map<String, Object?> _changedSettings(
    Document before,
    Document after,
  ) => {
    for (final MapEntry(:key, :value) in after.settings.entries)
      if (jsonEncode(value) != jsonEncode(before.settings[key])) key: value,
  };

  Future<int> _inTurn(Future<int> Function() work) {
    final result = _queue.then((_) async {
      await _restored;
      final revision = await work();
      await _saveHistory();
      return revision;
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }
}
