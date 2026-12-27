import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/packs/pack_contents.dart';
import 'package:openlauncher_domain/nodes/node.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// What `{{settings...}}` reads, by pack id: the variables of each pack's
/// node with the user's override on them, secrets left out. Made again only
/// when the packs or their overrides change.
final packValuesProvider =
    Provider.autoDispose<Map<String, Map<String, Object?>>>((ref) {
      final packs = ref.watch(packContentsProvider).value ?? const [];
      final saved = ref.watch(
        configProvider.select(
          (config) => jsonEncode(
            _overridesOf(packs, config.value?.overrides ?? const {}),
          ),
        ),
      );
      final overrides = overridesFromJson(jsonDecode(saved));
      return {
        for (final contents in packs)
          contents.pack.id: contents.pack.valuesWith(
            overrides[contents.pack.id],
          ),
      };
    });

/// The values of [packId], once the packs and the config are read.
Future<Map<String, Object?>> valuesOfPack(Ref ref, String? packId) async {
  if (packId == null) return const {};
  await ref.read(configProvider.future);
  await ref.read(packContentsProvider.future);
  return ref.read(packValuesProvider)[packId] ?? const {};
}

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

Overrides _overridesOf(List<PackContents> packs, Overrides overrides) => {
  for (final contents in packs) contents.pack.id: ?overrides[contents.pack.id],
};
