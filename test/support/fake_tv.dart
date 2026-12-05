import 'dart:async';
import 'dart:convert';

import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/editor/tv/tv.dart';
import 'package:openlauncher_domain/edits/edits.dart';

/// A TV for the editor's tests. It does what it is sent, as the real one does:
/// an edit is done to its document, and the page is told the new state.
class FakeTv extends TvApi {
  FakeTv(TvState state, {List<Prefab> shippedPrefabs = const []})
    : _state = state,
      _shipped = {for (final prefab in shippedPrefabs) prefab.id: prefab} {
    pushed.add(state);
  }

  TvState _state;

  /// The prefabs packs ship, by id.
  final Map<String, Prefab> _shipped;

  /// What the TV tells the page, as it does after every change.
  final pushed = StreamController<TvState>();

  /// What it was sent, a short phrase for each.
  final sent = <String>[];

  /// When set, it refuses edits, giving this reason.
  String? editRefusal;

  /// The layout a reset goes back to.
  Layout startingLayout = Layout.blank();

  var _revision = 0;
  var _history = History();

  /// The TV starting again forgets what could be undone.
  void restart() => _history = History();

  Layout get layout => _state.config.layout;

  LauncherConfig get config => _state.config;

  @override
  Future<int> runEdit(Map<String, Object?> edit, {int? basedOn}) async {
    if (editRefusal case final reason?) throw EditRefused(reason);
    final done = Edit.fromJson(edit);
    sent.add(describeEdit(done));
    _history.recordChange(_session, _applyAndReturnUndo(done));
    return _pushed();
  }

  @override
  Future<int> undoEdit() async {
    final undo =
        _history.nextUndo(_session) ??
        (throw const EditRefused('There is nothing to undo.'));
    sent.add('undo');
    _history.recordUndo(_session, _applyAndReturnUndo(undo));
    return _pushed();
  }

  @override
  Future<int> redoEdit() async {
    final redo =
        _history.nextRedo(_session) ??
        (throw const EditRefused('There is nothing to redo.'));
    sent.add('redo');
    _history.recordRedo(_session, _applyAndReturnUndo(redo));
    return _pushed();
  }

  static const _session = 'editor';

  /// Does [edit] and returns the one that takes it back.
  Edit _applyAndReturnUndo(Edit edit) {
    final before = Document(
      layout: layout,
      settings: config.open,
      layoutIsTheUsers: config.ownLayout,
      startingLayout: startingLayout,
      prefabs: {
        ..._shipped,
        for (final prefab in config.prefabs) prefab.id: prefab,
      },
      shippedPrefabs: _shipped,
    );
    final after = edit.applyTo(before);
    final back = edit.undoing(before);
    _state = _stateWith(
      config
          .patched({
            for (final MapEntry(:key, :value) in after.settings.entries)
              if (jsonEncode(value) != jsonEncode(before.settings[key]))
                key: value,
          })
          .copyWith(layout: after.layout),
    );
    return back;
  }

  int _pushed() {
    pushed.add(_state);
    return ++_revision;
  }

  TvState _stateWith(LauncherConfig config) => TvState(
    nodes: _state.nodes,
    config: config,
    visuals: _state.visuals,
    packs: _state.packs,
    widgetProviders: _state.widgetProviders,
    access: _state.access,
    nowPlaying: _state.nowPlaying,
    update: _state.update,
  );
}

/// An edit in a word or two, for what a test expects the TV was sent.
String describeEdit(Edit edit) =>
    edit.sliceEdits.map(_describeSlice).join(' + ');

String _describeSlice(SliceEdit edit) {
  if (edit.address is! DocumentAddress) return 'edit';
  final keys = {
    for (final op in edit.ops)
      switch (op) {
        SetSetting(:final key) || SetEntry(:final key) => key,
        ResetLayout() => 'revert',
        _ => 'layout',
      },
  };
  return keys.contains('revert') ? 'revert' : 'config ${keys.join(' ')}';
}
