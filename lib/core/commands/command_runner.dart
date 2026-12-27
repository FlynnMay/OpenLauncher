import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/commands/command_history_store.dart';
import 'package:openlauncher/core/commands/commands_interface.dart';
import 'package:openlauncher/core/commands/document_provider.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/nodes/node.dart';

/// Runs edits on the document this app holds, one at a time.
class CommandRunner implements Commands {
  CommandRunner(this._ref);

  final Ref _ref;
  var _history = History();
  final _log = EditLog();
  Future<void> _queue = Future.value();

  /// What the sessions could undo before the app last stopped.
  late final Future<void> _restored = _restoreHistory();

  Future<void> _restoreHistory() async {
    try {
      _history = History.fromJson(
        await _ref.read(commandHistoryStoreProvider).load(),
      );
    } on Object catch (error) {
      debugPrint('Starting without the undo history: $error');
    }
  }

  /// Kept after every change, so a restart loses nothing. A failure to keep it
  /// does not fail the change.
  Future<void> _saveHistory() async {
    try {
      await _ref.read(commandHistoryStoreProvider).save(_history.toJson());
    } on Object catch (error) {
      debugPrint('Could not keep the undo history: $error');
    }
  }

  @override
  Future<int> run(
    Edit edit, {
    String session = launcherSession,
    int? basedOn,
  }) => _inTurn(() async {
    if (basedOn != null) _refuseIfOthersChangedSince(basedOn, session, edit);
    _history.recordChange(session, await _applyAndSaveReturningUndo(edit));
    return _logged(session, EditCause.run, edit);
  });

  @override
  Future<int> undo({String session = launcherSession}) => _inTurn(() async {
    final edit =
        _history.nextUndo(session) ?? (throw const EditRefused(_noUndo));
    _history.recordUndo(session, await _applyAndSaveReturningUndo(edit));
    return _logged(session, EditCause.undo, edit);
  });

  @override
  Future<int> redo({String session = launcherSession}) => _inTurn(() async {
    final edit =
        _history.nextRedo(session) ?? (throw const EditRefused(_noRedo));
    _history.recordRedo(session, await _applyAndSaveReturningUndo(edit));
    return _logged(session, EditCause.redo, edit);
  });

  /// What [session] looked at has been changed by someone else in the places
  /// [edit] changes, or too long ago to tell: what it is making would
  /// overwrite their work. Changes elsewhere do not matter.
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

  /// What a logged edit changed; everything if it cannot be read.
  static Set<String> _areasOf(EditLogEntry entry) {
    try {
      return Edit.fromJson(entry.edit).areas;
    } on Object {
      return const {everywhere};
    }
  }

  static const staleView =
      'Someone else changed this. It has been reloaded; try again.';

  @override
  int get revision => _log.revision;

  void close() => _log.close();

  @override
  Stream<EditLogEntry> get entries => _log.added;

  @override
  Future<List<EditLogEntry>?> entriesAfter(int revision) async =>
      _log.after(revision);

  /// Records that [edit] was done and returns the revision it left.
  int _logged(String session, EditCause cause, Edit edit) =>
      _log.record(session: session, cause: cause, edit: edit.toJson()).revision;

  static const _noUndo = 'There is nothing to undo.';
  static const _noRedo = 'There is nothing to redo.';

  /// Does [edit] and returns the one that takes it back.
  Future<Edit> _applyAndSaveReturningUndo(Edit edit) async {
    final before = await _ref.read(documentProvider.future);
    final after = edit.applyTo(before);
    final back = edit.undoing(before);
    final changed = _changedSettings(before, after);
    if (LauncherConfig.settingsValidationError(changed) case final reason?) {
      throw EditRefused(reason);
    }
    if (changed.containsKey(Document.overridesKey)) {
      checkPackOverrides(
        await _ref.read(packsProvider.future),
        overridesFromJson(changed[Document.overridesKey]),
        saved: overridesFromJson(before.settings[Document.overridesKey]),
      );
    }
    final controller = _ref.read(configProvider.notifier);
    if (before.layoutIsTheUsers && !after.layoutIsTheUsers) {
      await controller.revertLayout();
    } else if (!identical(after.layout, before.layout)) {
      await controller.setLayout(after.layout);
    }
    if (changed.isNotEmpty) await controller.patch(changed);
    return back;
  }

  static Map<String, Object?> _changedSettings(
    Document before,
    Document after,
  ) => {
    for (final MapEntry(:key, :value) in after.settings.entries)
      if (jsonEncode(value) != jsonEncode(before.settings[key])) key: value,
  };

  /// Two edits at once would both read the document before either saved.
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
