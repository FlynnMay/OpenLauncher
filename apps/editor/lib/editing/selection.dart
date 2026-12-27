import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_engine/kernel/config.dart';

final selectionProvider = NotifierProvider<Selection, Set<String>>(
  Selection.new,
);

class Selection extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void tap(String id, {required bool adding}) {
    if (!adding) {
      state = {id};
    } else if (state.contains(id)) {
      state = {...state}..remove(id);
    } else {
      state = {...state, id};
    }
  }

  void press(String id) {
    final keys = HardwareKeyboard.instance;
    tap(
      id,
      adding:
          ref.read(selectSeveralProvider) ||
          keys.isControlPressed ||
          keys.isShiftPressed ||
          keys.isMetaPressed,
    );
  }

  void clear() {
    if (state.isNotEmpty) state = const {};
  }

  void restore(Set<String> ids) => state = ids;
}

final inspectLauncherProvider = NotifierProvider<InspectLauncher, bool>(
  InspectLauncher.new,
);

class InspectLauncher extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool launcher) => state = launcher;
}

final selectSeveralProvider = NotifierProvider<SelectSeveral, bool>(
  SelectSeveral.new,
);

class SelectSeveral extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool several) => state = several;
}

final selectedProvider = Provider<List<Found>>((ref) {
  final layout = ref.watch(editedLayoutProvider);
  final ids = ref.watch(selectionProvider);
  return layout == null || ids.isEmpty ? const [] : findItems(layout, ids);
});

final barReplayProvider = NotifierProvider<BarReplay, bool>(BarReplay.new);

class BarReplay extends Notifier<bool> {
  @override
  bool build() => false;

  Future<void> play() async {
    if (state) return;
    state = true;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (ref.mounted) state = false;
  }
}

final selectedHandedProvider = Provider<Map<String, Node>>((ref) {
  final layout = ref.watch(configProvider).value?.layout;
  return {
    for (final one in ref.watch(selectedProvider))
      if (one.item.isInstance)
        for (final id in one.item.handed)
          if (layout?.node(id) != null) id: layout!.node(id)!,
  };
});

final inboxProvider = Provider<String?>(
  (ref) => ref.watch(configProvider).value?.layout.inbox,
);
