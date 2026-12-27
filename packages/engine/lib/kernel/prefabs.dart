import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';

final shippedPrefabsProvider = Provider<Map<String, Prefab>>(
  (ref) => ref.watch(packsProvider).value?.prefabs ?? const {},
);

final prefabsProvider = Provider<Map<String, Prefab>>((ref) {
  final own = ref.watch(
    configProvider.select((config) => config.value?.prefabs ?? const []),
  );
  return {
    ...ref.watch(shippedPrefabsProvider),
    for (final prefab in own) prefab.id: prefab,
  };
});
