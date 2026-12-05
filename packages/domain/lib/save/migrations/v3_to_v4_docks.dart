import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/save/migrations/save_json.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// A dock is an overlay: a `dock` module joins the node's `overlay`, its
/// `position` the overlay's `dock`, and the middle is `middle`.
void docksAreOverlays(Json save, Device device) => _docksJoined(save, false);

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

/// [partial] is true under an instance or overrides, which add to a docked
/// prefab and so keep what they say without a position.
void _docksJoined(Object? json, bool partial) {
  switch (json) {
    case final Json map:
      final inPrefab = partial || map.containsKey('prefab');
      if (map['modules'] case final Json modules) {
        _dockJoined(modules, inPrefab);
      }
      for (final MapEntry(:key, :value) in map.entries) {
        _docksJoined(value, inPrefab || key == 'overrides');
      }
    case final List<Object?> list:
      for (final item in list) {
        _docksJoined(item, partial);
      }
  }
}

void _dockJoined(Json modules, bool partial) {
  final dock = modules.remove('dock');
  if (dock is! Json || _off(dock)) return;
  final at = switch (dock['position']) {
    'center' => 'middle',
    final String at => at,
    _ => null,
  };
  if (at == null && !partial) return;
  final values = {
    ...without(dock, {'position'}),
    'dock': ?at,
  };
  modules['overlay'] = switch (modules['overlay']) {
    final Json overlay when !_off(overlay) => {...values, ...overlay},
    _ => values,
  };
}

bool _off(Json module) => module[enabledKey] == false;
