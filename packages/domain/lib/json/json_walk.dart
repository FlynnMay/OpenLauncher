typedef EntryWalker = Object? Function(
  String key,
  Object? value,
  Object? Function(Object?) walk,
);

Object? _walkEntry(String key, Object? value, Object? Function(Object?) walk) =>
    walk(value);

Object? walkJson(
  Object? json, {
  required Object? Function(String text) onText,
  EntryWalker onEntry = _walkEntry,
}) {
  Object? walk(Object? value) => switch (value) {
    final String text => onText(text),
    final List<Object?> list => [for (final item in list) walk(item)],
    final Map<Object?, Object?> map => {
      for (final MapEntry(:key, :value) in map.entries)
        if (key is String) key: onEntry(key, value, walk),
    },
    _ => value,
  };
  return walk(json);
}
