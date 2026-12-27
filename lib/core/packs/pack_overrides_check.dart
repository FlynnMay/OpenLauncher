import 'dart:convert';

import 'package:openlauncher/core/packs/pack.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/packs/pack_node.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// Throws [FormatException] unless every value [overrides] gives a variable
/// of a pack fits its field. Secrets do not go this way. A value that is as
/// it was in [saved] is not checked: a pack update that drops a variable must
/// not stop the others from being saved.
void checkPackOverrides(
  List<Pack> packs,
  Overrides overrides, {
  Overrides saved = const {},
}) {
  for (final MapEntry(key: id, value: override) in overrides.entries) {
    if (!Pack.validId(id)) continue;
    _checkValuesOf(
      packs.where((pack) => pack.id == id).firstOrNull,
      id,
      overriddenValues(override),
      overriddenValues(saved[id]),
    );
  }
}

/// The field at [path], `address.street`, among the variables of the pack
/// [packId] in [packs], if there is one.
FieldLeaf? fieldOf(List<Pack> packs, String? packId, String? path) {
  if (path == null) return null;
  for (final pack in packs) {
    if (pack.id == packId) return pack.fieldAt(path);
  }
  return null;
}

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

void _checkValuesOf(
  Pack? pack,
  String id,
  Map<String, Object?> values,
  Map<String, Object?> saved,
) {
  for (final MapEntry(:key, :value) in values.entries) {
    if (_isAsSaved(saved, key, value)) continue;
    final field = pack?.variableFields[key];
    if (field == null || field.secret || !field.accepts(value)) {
      throw FormatException('Not a value for a variable of $id: $key');
    }
  }
}

bool _isAsSaved(Map<String, Object?> saved, String key, Object? value) =>
    saved.containsKey(key) && jsonEncode(saved[key]) == jsonEncode(value);
