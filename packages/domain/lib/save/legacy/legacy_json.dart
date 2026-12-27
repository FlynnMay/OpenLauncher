import 'package:openlauncher_domain/save/save_json.dart';

export 'package:openlauncher_domain/save/save_json.dart';

Json? layoutOf(Json save) => switch (save['layout']) {
  final Json layout => layout,
  _ => null,
};

Iterable<Json> layerRoots(Json save) => [
  for (final layer in objectsIn(layoutOf(save) ?? const {}, 'layers'))
    if (layer['root'] case final Json root) root,
];

Iterable<Json> prefabRoots(Json save) => [
  for (final prefab in objectsIn(save, 'prefabs'))
    if (prefab['root'] case final Json root) root,
];

const slotLayoutModules = {'layout', 'scroll', 'prefabRules'};

Iterable<String> stringsIn(Object? json) =>
    json is List<Object?> ? json.whereType<String>() : const [];
