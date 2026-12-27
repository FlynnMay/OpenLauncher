import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/packs/icon_set.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';

final installedPacksProvider =
    AsyncNotifierProvider<HostPart<List<Pack>>, List<Pack>>(
      () => HostPart((state) => state.packs),
    );

final packsProvider = FutureProvider<Packs>((ref) async {
  final installed = await ref.watch(installedPacksProvider.future);
  final read = ref.watch(hostLinkProvider).packFile;
  return Packs.read(installed, (pack, path) async {
    final bytes = await read(pack, path);
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  });
});

IconSet? _readIndex((String, Uint8List) index) => IconSet.fromJson(
  index.$1,
  decodeJson(utf8.decode(index.$2), source: 'icons/${index.$1}.json'),
);

final _families = <String>{};

final iconSetProvider = FutureProvider.family<IconSet?, String>((
  ref,
  id,
) async {
  final pack = await ref.watch(
    installedPacksProvider.selectAsync((packs) => Packs(packs).withIconSet(id)),
  );
  if (pack == null) return null;
  final read = ref.watch(hostLinkProvider).packFile;
  final index =
      await read(pack, 'icons/$id.json') ?? await read(pack, 'icons/$id.jsonc');
  if (index == null) return null;
  final set = await compute(_readIndex, (id, index));
  if (set == null) return null;
  final family = 'pack/${pack.id}/${set.font}/${pack.version}/${pack.bytes}';
  if (!_families.contains(family)) {
    final font = await read(pack, 'fonts/${set.font}');
    if (font == null) return null;
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
    _families.add(family);
  }
  return set.loadedAs(family);
});

final iconSetsProvider = FutureProvider<List<IconSet>>((ref) async {
  final ids = await ref.watch(
    installedPacksProvider.selectAsync(
      (packs) => [for (final pack in packs) ...pack.iconSets].join(' '),
    ),
  );
  return [
    for (final id in ids.split(' '))
      if (id.isNotEmpty) ?await ref.watch(iconSetProvider(id).future),
  ];
});

final packValuesProvider =
    Provider.autoDispose<Map<String, Map<String, Object?>>>((ref) {
      final packs = ref.watch(packsProvider).value?.all ?? const [];
      final saved = ref.watch(
        configProvider.select(
          (config) => jsonEncode(
            config.value?.overrides.of(packs.map((pack) => pack.id)),
          ),
        ),
      );
      final overrides = Overrides.fromJson(jsonDecode(saved));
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
