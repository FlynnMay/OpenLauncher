import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/access/access.dart';
import 'package:openlauncher/core/components/components.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/packs/pack_secrets.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/core/updates/updates.dart';
import 'package:openlauncher/server/media_store.dart';
import 'package:path/path.dart' as p;

String _iconUrl(String id, String source) =>
    '/api/icon?id=${Uri.encodeQueryComponent(id)}'
    '&v=${source.hashCode.toRadixString(36)}';

final configPageStateProvider = FutureProvider<Map<String, Object?>>((
  ref,
) async {
  final nodes = await ref.watch(nodesProvider.future);
  final config = await ref.watch(configProvider.future);
  final prefabs = ref.watch(prefabsProvider);
  final providers = await ref.watch(widgetProvidersProvider.future);
  final packs = await ref.watch(packsProvider.future);
  final playing = ref.watch(nowPlayingProvider).value;
  return {
    'nodes': [
      for (final node in nodes)
        switch (node.data[NodePicture.icon]) {
          final String source => node.withData({
            NodePicture.icon: _iconUrl(node.id, source),
          }),
          _ => node,
        }.toJson(),
    ],
    'layout': layoutWith(config.layout, nodes, prefabs).toJson(),
    'ownLayout': config.ownLayout,
    'visuals': [
      for (final type in visualModules)
        if (type != appWidgetModule || providers.isNotEmpty)
          {
            'module': type.name,
            'label': type.label,
            'w': type.size.$1,
            'h': type.size.$2,
          },
    ],
    'widgetProviders': [
      for (final provider in providers)
        {'id': provider.id, 'label': provider.label, 'app': provider.appLabel},
    ],
    'config': MediaStore.withIds(config.open),
    'packs': [for (final pack in packs.all) pack.toJson()],
    'secrets': {
      for (final MapEntry(:key, :value) in (await ref.watch(
        packSecretsProvider.future,
      )).entries)
        key: value.keys.toList(),
    },
    'update': ref.watch(updateStateProvider).toJson(),
    'access': {
      for (final access in Access.values)
        access.name: await ref.watch(accessProvider(access).future),
    },
    'nowPlaying': playing == null
        ? null
        : {
            'package': playing.packageName,
            'app': playing.appLabel,
            'title': playing.title,
            'artist': playing.artist,
            'playing': playing.playing,
            'art': switch (playing.artPath) {
              null => null,
              final path =>
                '/api/playing/art?id=${Uri.encodeQueryComponent(p.basename(path))}',
            },
          },
  };
});
