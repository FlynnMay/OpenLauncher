import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';

final widgetsArea = Area('widgets', running: [_cleanupProvider]);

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
