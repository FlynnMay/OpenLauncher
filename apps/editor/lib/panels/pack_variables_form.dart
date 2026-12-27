import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';

class PackVariablesForm extends ConsumerWidget {
  const PackVariablesForm(this.pack, {super.key});

  final Pack pack;

  void _override(Document doc, Map<String, Object?> values) =>
      doc.override(pack.id, {
        for (final name in pack.variableFields.keys)
          name: values.containsKey(name) ? {'value': values[name]} : null,
      }, variablesModule.name);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider).value;
    if (config == null) return const SizedBox.shrink();
    final own = config.overrides.variableValues(pack.id);
    final secrets = ref.watch(hostPageProvider).value?.secrets[pack.id] ?? {};
    final api = ref.read(hostClientProvider);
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
