import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/editor/editing/editing.dart';
import 'package:openlauncher/editor/tv/tv.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/packs/pack_node.dart';

/// What [pack] asks the user for: its variables. A plain value is saved as an
/// override of the pack's node; a secret goes to the TV on its own and is
/// never shown again.
class PackVariablesForm extends ConsumerWidget {
  const PackVariablesForm(this.pack, {super.key});

  final Pack pack;

  /// Saves [values]; one that is not there goes back to the pack's own.
  void _override(Document doc, Map<String, Object?> values) =>
      doc.override(pack.id, {
        for (final name in pack.variableFields.keys)
          name: values.containsKey(name) ? {'value': values[name]} : null,
      }, variablesModule.name);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider).value;
    if (config == null) return const SizedBox.shrink();
    final own = overriddenValues(config.overrides[pack.id]);
    final secrets = ref.watch(tvStateProvider).value?.secrets[pack.id] ?? {};
    final api = ref.read(tvApiProvider);
    void save(Map<String, Object?> values) =>
        editDocument(context, ref, (doc) => _override(doc, values));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: optionFields(
          options: [
            for (final MapEntry(:key, value: field)
                in pack.variableFields.entries)
              field.toField(
                key,
                findAt: (path, text) => api.fieldOptions(pack.id, path, text),
                secretAt: (path) => FieldSecret(
                  isSet: secrets.contains(path),
                  replace: (value) => api.setSecret(pack.id, path, value),
                  clear: () => api.clearSecret(pack.id, path),
                ),
              ),
          ],
          values: own,
          onChanged: save,
          marked: {
            for (final MapEntry(:key, value: field)
                in pack.variableFields.entries)
              if (field.defaultValue != null && own.containsKey(key)) key,
          },
          revertTip: "Revert to the pack's",
          onRevert: (name) => save({...own}..remove(name)),
        ),
      ),
    );
  }
}
