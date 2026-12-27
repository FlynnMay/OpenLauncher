import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

typedef PrefabMode = ({
  String id,
  String? variant,
  double? height,
  Map<String, String> previews,
  String? via,
});

final prefabTrailProvider = NotifierProvider<PrefabTrail, List<PrefabMode>>(
  PrefabTrail.new,
);

class PrefabTrail extends Notifier<List<PrefabMode>> {
  @override
  List<PrefabMode> build() => const [];

  void open(
    String id, {
    Map<String, String> previews = const {},
    String? via,
    bool nested = false,
  }) => state = [
    if (nested) ...state,
    (id: id, variant: null, height: null, previews: previews, via: via),
  ];

  void _change(PrefabMode Function(PrefabMode mode) how) {
    if (state.isEmpty) return;
    state = [...state.take(state.length - 1), how(state.last)];
  }

  void show(String? variant) => _change(
    (mode) => (
      id: mode.id,
      variant: variant,
      height: mode.height,
      previews: mode.previews,
      via: mode.via,
    ),
  );

  void drawAt(double? height) => _change(
    (mode) => (
      id: mode.id,
      variant: mode.variant,
      height: height,
      previews: mode.previews,
      via: mode.via,
    ),
  );

  void preview(String name, String with_) => _change(
    (mode) => (
      id: mode.id,
      variant: mode.variant,
      height: mode.height,
      previews: {...mode.previews, name: with_},
      via: mode.via,
    ),
  );

  void backTo(int length) => state = state.take(length).toList();

  void restore(List<PrefabMode> trail) {
    final runtime = ref.read(runtimeVarsProvider.notifier);
    final prefabs = ref.read(prefabsProvider);
    if (prefabs[state.lastOrNull?.id]?.root.id case final root?) {
      runtime.clear(root);
    }
    state = trail;
    final mode = trail.lastOrNull;
    if (prefabs[mode?.id]?.root.id case final root?) {
      for (final MapEntry(key: name, value: id) in mode!.previews.entries) {
        runtime.set(root, name, id);
      }
    }
  }
}

final prefabModeProvider = Provider<PrefabMode?>(
  (ref) => ref.watch(prefabTrailProvider).lastOrNull,
);

final editedPrefabProvider = Provider<Prefab?>((ref) {
  final mode = ref.watch(prefabModeProvider);
  return mode == null ? null : ref.watch(prefabsProvider)[mode.id];
});

final editedLayoutProvider = Provider<Layout?>((ref) {
  final layout = ref.watch(
    configProvider.select((config) => config.value?.layout),
  );
  final prefab = ref.watch(editedPrefabProvider);
  final mode = ref.watch(prefabModeProvider);
  if (layout == null) return null;
  final shown = ref.watch(currentScreenProvider.select((one) => one?.id));
  return prefab == null
      ? withSlotLayoutsIn(
          shown == null
              ? layout
              : layout.copyWith(
                  startup: Startup(shown, remember: layout.startup.remember),
                ),
          ref.watch(prefabsProvider),
        )
      : prefabAsLayout(prefab, mode?.variant, mode?.height);
});
