import 'package:openlauncher_domain/save/migrations/save_json.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// A feed is a source: a saved node's `feed` is its `source`, and a `feed`
/// module is a `source` module that names its source `from`.
void feedsAreSources(Json save, Device device) {
  for (final node in objectsIn(save, 'entities')) {
    if (node.remove('feed') case final Object source) node['source'] = source;
  }
  _modulesRenamed(save);
}

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

void _modulesRenamed(Object? json) {
  switch (json) {
    case final Json map:
      if (map['modules'] case final Json modules) _feedModuleRenamed(modules);
      map.values.forEach(_modulesRenamed);
    case final List<Object?> list:
      list.forEach(_modulesRenamed);
  }
}

void _feedModuleRenamed(Json modules) {
  final feed = modules.remove('feed');
  if (feed is! Json) return;
  modules['source'] = {
    for (final MapEntry(:key, :value) in feed.entries)
      key == 'source' ? 'from' : key: value,
  };
}
