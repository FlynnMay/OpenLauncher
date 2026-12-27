import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';

final widgetsArea = Area(
  'widgets',
  running: [_cleanupProvider],
  report: _withVisuals,
);

final widgetProvidersProvider =
    AsyncNotifierProvider<Watched<List<WidgetProvider>>, List<WidgetProvider>>(
      () => Watched(
        (has) async => await has.appWidgets?.listWidgetProviders() ?? const [],
        (has) => has.apps?.appsChanged,
      ),
    );

typedef WidgetBinding = ({String itemId, String provider});

final widgetIdProvider = FutureProvider.family<int?, WidgetBinding>(
  (ref, binding) async => ref
      .watch(capabilitiesProvider)
      .appWidgets
      ?.bindWidget(binding.itemId, binding.provider),
);

final _cleanupProvider = Provider<void>((ref) {
  ref.listen(configProvider, (_, next) {
    final layout = next.value?.layout;
    if (layout == null) return;
    ref.read(capabilitiesProvider).appWidgets?.pruneWidgets([
      for (final item in layout.items)
        if (item.has(appWidgetModule.name)) item.id,
    ]);
  }, fireImmediately: true);
});

Future<DeviceReport> _withVisuals(Ref ref, DeviceReport report) async {
  final providers = await ref.watch(widgetProvidersProvider.future);
  return report.copyWith(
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
  );
}
