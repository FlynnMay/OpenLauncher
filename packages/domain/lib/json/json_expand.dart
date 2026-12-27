import 'package:openlauncher_domain/json/json_read.dart';

class DefsLevel {
  const DefsLevel(this.label, this.defs);

  final String label;
  final Json defs;
}

class JsonExpandError extends FormatException {
  JsonExpandError(String reason, {String? source, String at = ''})
    : super([?source, if (at.isNotEmpty) at, reason].join(': '));
}

DefsLevel defsLevelOf(Object? json, String source) => switch (json) {
  {r'$defs': final Map<Object?, Object?> defs} => DefsLevel(
    source,
    jsonStringKeyed(defs),
  ),
  final Map<Object?, Object?> map when !map.containsKey(r'$defs') => DefsLevel(
    source,
    const {},
  ),
  _ => throw JsonExpandError(r'"$defs" must be an object', source: source),
};

Object? expandJson(
  Object? json, {
  List<DefsLevel> levels = const [],
  String? source,
}) => _Expander(source).expand(json, levels);

Object? jsonMergePatch(Object? base, Object? over) {
  if (over is! Map<Object?, Object?>) return over;
  final merged = <Object?, Object?>{if (base is Map<Object?, Object?>) ...base};
  for (final MapEntry(:key, :value) in over.entries) {
    if (value == null) {
      merged.remove(key);
    } else {
      merged[key] = jsonMergePatch(merged[key], value);
    }
  }
  return merged;
}

const _use = r'$use';
const _spread = r'$spread';
const _defs = r'$defs';
const _dropped = {r'$schema', r'$comment'};

const _maxValues = 200000;

class _Expander {
  _Expander(this.source);

  final String? source;
  final _path = <String>[];
  final _active = <Object>[];
  var _values = 0;

  JsonExpandError _fail(String reason) =>
      JsonExpandError(reason, source: source, at: _at);

  String get _at => _path.isEmpty ? '' : '/${_path.join('/')}';

  Object? expand(Object? node, List<DefsLevel> levels) {
    if (++_values > _maxValues) {
      throw _fail(
        'It grows past $_maxValues values; a chunk is probably using itself '
        'many times',
      );
    }
    return switch (node) {
      final List<Object?> list => _list(list, levels),
      final Map<Object?, Object?> map => _object(jsonStringKeyed(map), levels),
      _ => node,
    };
  }

  List<Object?> _list(List<Object?> list, List<DefsLevel> levels) => [
    for (final (index, item) in list.indexed) ..._item(index, item, levels),
  ];

  List<Object?> _item(int index, Object? item, List<DefsLevel> levels) {
    _path.add('$index');
    try {
      return switch (item) {
        final Map<Object?, Object?> map when map.containsKey(_spread) =>
          _spreading(jsonStringKeyed(map), levels),
        _ => [expand(item, levels)],
      };
    } finally {
      _path.removeLast();
    }
  }

  Object? _object(Json map, List<DefsLevel> levels) {
    if (map.containsKey(_spread)) {
      throw _fail(r'$spread belongs on its own as an item of a list');
    }
    final here = _withOwnDefs(map, levels);
    final using = map.containsKey(_use);
    final over = <String, Object?>{
      for (final MapEntry(:key, :value) in map.entries)
        if (!_dropped.contains(key) && key != _defs && key != _use)
          key: _child(key, value, here),
    };
    return using ? jsonMergePatch(_chunk(map, here), over) : over;
  }

  Object? _child(String key, Object? value, List<DefsLevel> levels) {
    _path.add(key);
    try {
      return expand(value, levels);
    } finally {
      _path.removeLast();
    }
  }

  List<DefsLevel> _withOwnDefs(Json map, List<DefsLevel> levels) =>
      switch (map[_defs]) {
        null => levels,
        final Map<Object?, Object?> defs => [
          DefsLevel(source ?? 'this file', jsonStringKeyed(defs)),
          ...levels,
        ],
        _ => throw _fail(r'"$defs" must be an object'),
      };

  Object? _chunk(Json map, List<DefsLevel> levels) {
    final found = _find(map[_use], levels);
    final def = found.def;
    if (def is! Map<Object?, Object?>) {
      throw _fail(
        '"${found.name}" is a list; put it in a list with '
        '{"\$spread": "${found.name}"}',
      );
    }
    return _inside(def, () => expand(jsonStringKeyed(def), found.inside));
  }

  List<Object?> _spreading(Json map, List<DefsLevel> levels) {
    final stray = map.keys.where((key) => key != _spread);
    if (stray.isNotEmpty) {
      throw _fail(
        r'$spread takes no other key, but has "'
        '${stray.first}"',
      );
    }
    final found = _find(map[_spread], levels);
    final def = found.def;
    if (def is! List<Object?>) {
      throw _fail('"${found.name}" is not a list, so it cannot be spread');
    }
    return _inside(def, () => _list(def, found.inside));
  }

  T _inside<T>(Object def, T Function() run) {
    if (_active.any((going) => identical(going, def))) {
      throw _fail('Chunks use each other in a circle');
    }
    _active.add(def);
    try {
      return run();
    } finally {
      _active.removeLast();
    }
  }

  ({String name, Object? def, List<DefsLevel> inside}) _find(
    Object? name,
    List<DefsLevel> levels,
  ) {
    if (name is! String) throw _fail('The name of a chunk must be text');
    for (final (index, level) in levels.indexed) {
      if (level.defs.containsKey(name)) {
        return (
          name: name,
          def: level.defs[name],
          inside: levels.sublist(index),
        );
      }
    }
    throw _fail('"$name" is not defined here, in its type or in the pack');
  }
}
