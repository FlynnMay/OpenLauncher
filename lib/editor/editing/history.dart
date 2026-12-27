import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher/editor/editing/prefab_mode.dart';
import 'package:openlauncher/editor/editing/selection.dart';
import 'package:openlauncher_domain/edits/edits.dart';

typedef Moment = ({Set<String> selection, List<PrefabMode> trail});

typedef Moments = ({List<Moment> past, List<Moment> future});

final historyProvider = NotifierProvider<EditorHistory, Moments>(
  EditorHistory.new,
);

class EditorHistory extends Notifier<Moments> {
  static const limit = 100;

  @override
  Moments build() => (past: const [], future: const []);

  Moment _currentViewMoment() => (
    selection: ref.read(selectionProvider),
    trail: ref.read(prefabTrailProvider),
  );

  void recordChange() {
    final past = [...state.past, _currentViewMoment()];
    state = (
      past: past.sublist(past.length > limit ? past.length - limit : 0),
      future: const [],
    );
  }

  Future<void> undo() => _undoOrRedo(back: true);

  Future<void> redo() => _undoOrRedo(back: false);

  Future<void> _undoOrRedo({required bool back}) async {
    final from = back ? state.past : state.future;
    if (from.isEmpty) return;
    final link = ref.read(hostLinkProvider);
    try {
      await (back ? link.undo() : link.redo());
    } on EditRefused {
      state = (past: const [], future: const []);
      rethrow;
    }
    final to = from.last, rest = from.sublist(0, from.length - 1);
    final now = _currentViewMoment();
    state = back
        ? (past: rest, future: [...state.future, now])
        : (past: [...state.past, now], future: rest);
    ref.read(prefabTrailProvider.notifier).restore(to.trail);
    ref.read(selectionProvider.notifier).restore(to.selection);
  }
}
