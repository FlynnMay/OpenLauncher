import 'package:openlauncher_domain/json/json_read.dart';

export 'package:openlauncher_domain/json/json_read.dart'
    show Json, jsonEquals, jsonObject;

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// The objects listed under [key].
List<Json> objectsIn(Json json, String key) => [
  if (json[key] case final List<Object?> entries)
    for (final entry in entries)
      if (entry is Json) entry,
];

/// [json] without [keys].
Json without(Json json, Set<String> keys) => {
  for (final MapEntry(:key, :value) in json.entries)
    if (!keys.contains(key)) key: value,
};
