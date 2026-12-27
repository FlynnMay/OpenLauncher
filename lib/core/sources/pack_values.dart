import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher_domain/nodes/node.dart';

final packValuesProvider =
    Provider.autoDispose<Map<String, Map<String, Object?>>>((ref) {
      final packs = ref.watch(packsProvider).value?.all ?? const [];
      final saved = ref.watch(
        configProvider.select(
          (config) => jsonEncode(
            _overridesOf(packs, config.value?.overrides ?? const {}),
          ),
        ),
      );
      final overrides = overridesFromJson(jsonDecode(saved));
      return {
        for (final pack in packs) pack.id: pack.valuesWith(overrides[pack.id]),
      };
    });

Future<Map<String, Object?>> valuesOfPack(Ref ref, String? packId) async {
  if (packId == null) return const {};
  await ref.read(configProvider.future);
  await ref.read(packsProvider.future);
  return ref.read(packValuesProvider)[packId] ?? const {};
}

Overrides _overridesOf(List<Pack> packs, Overrides overrides) => {
  for (final pack in packs) pack.id: ?overrides[pack.id],
};
