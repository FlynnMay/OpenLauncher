import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/areas/now_playing/now_playing_area.dart';
import 'package:openlauncher_engine/areas/updates/update_controller.dart';
import 'package:openlauncher_engine/areas/widgets/widgets_area.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';

final deviceReportProvider = FutureProvider<DeviceReport>((ref) async {
  final nodes = await ref.watch(nodesProvider.future);
  final providers = await ref.watch(widgetProvidersProvider.future);
  final playing = ref.watch(nowPlayingProvider);
  return DeviceReport(
    nodes: nodes,
    visuals: [
      for (final type in visualModules)
        if (type != appWidgetModule || providers.isNotEmpty)
          {
            'module': type.name,
            'label': type.label,
            'w': type.size.$1,
            'h': type.size.$2,
          },
    ],
    widgetProviders: [
      for (final provider in providers)
        {'id': provider.id, 'label': provider.label, 'app': provider.appLabel},
    ],
    update: ref.watch(updateStateProvider).toJson(),
    access: {
      for (final access in Access.values)
        access.name: await ref.watch(accessProvider(access).future),
    },
    nowPlaying: playing == null
        ? null
        : {
            'package': playing.packageName,
            'app': playing.appLabel,
            'title': playing.title,
            'artist': playing.artist,
            'playing': playing.playing,
            'art': playing.artPath,
          },
  );
});

final deviceReportingProvider = Provider<void>((ref) {
  ref.listen(deviceReportProvider, (_, next) {
    if (next case AsyncData(:final value)) {
      ref.read(hostLinkProvider).report(value);
    }
  });
});
