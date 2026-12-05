import 'package:openlauncher_domain/save/migrations/save_json.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// A step is `{do, node, with}`: an address once written `run`, and an
/// action's node once named `entity` beside the rest of what it said.
void stepsInOneShape(Json save, Device device) => _reshaped(save);

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

const _triggers = {'press', 'hold', 'focus', 'blur', 'reveal', 'hide'};
const _oldNodeKey = 'entity';

void _reshaped(Object? json) {
  switch (json) {
    case final Json map:
      _reshapeHeld(map);
      map.values.forEach(_reshaped);
    case final List<Object?> list:
      list.forEach(_reshaped);
  }
}

/// The steps a trigger lists and the actions a node offers, wherever kept.
void _reshapeHeld(Json map) {
  for (final key in map.keys.toList()) {
    switch (map[key]) {
      case final List<Object?> steps when _triggers.contains(key):
        map[key] = [for (final step in steps) _stepOf(step)];
      case final Json actions when key == 'actions':
        map[key] = actions.map((name, one) => MapEntry(name, _actionOf(one)));
    }
  }
}

Object? _stepOf(Object? old) => switch (old) {
  {'run': final String address} => _addressStep(address, old as Json),
  {'do': final String name}
      when !old.containsKey('with') && !old.containsKey('node') =>
    _actionStep(name, old as Json),
  _ => old,
};

Json _addressStep(String address, Json old) {
  final args = {...jsonObject(old['with'])};
  final node = args.remove(_oldNodeKey);
  return {'do': address, 'node': ?node, if (args.isNotEmpty) 'with': args};
}

Json _actionStep(String name, Json old) {
  final args = without(old, {'do', _oldNodeKey});
  return {
    'do': name,
    'node': ?old[_oldNodeKey],
    if (args.isNotEmpty) 'with': args,
  };
}

Object? _actionOf(Object? old) {
  if (old is! Json || old['run'] is! String) return old;
  final then = switch (old['then']) {
    final List<Object?> several => several,
    null => const <Object?>[],
    final one => [one],
  };
  return {
    'do': old['run'],
    ...without(old, {'run', 'then'}),
    if (then.isNotEmpty) 'then': [for (final step in then) _thenStep(step)],
  };
}

/// What followed an action, once a whole action of its own: its address and
/// what it gave.
Object? _thenStep(Object? old) => switch (old) {
  {'run': final String address} => {
    'do': address,
    if (old['with'] case final Json args when args.isNotEmpty) 'with': args,
  },
  _ => old,
};
