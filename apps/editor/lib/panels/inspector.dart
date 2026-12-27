import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_editor/controls/id_label.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/panels/global_properties.dart';
import 'package:openlauncher_editor/panels/object_tree.dart';
import 'package:openlauncher_editor/panels/selected_properties.dart';
import 'package:openlauncher_editor/settings/prefab_settings.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';

class Inspector extends ConsumerWidget {
  const Inspector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final found = ref.watch(selectedProvider);
    final prefab = ref.watch(editedPrefabProvider);
    final layout = ref.watch(editedLayoutProvider);
    final launcher = ref.watch(inspectLauncherProvider);
    final screenRoot = layout?.start.root;
    final screenName = screenRoot == null || screenRoot.name.isEmpty
        ? (layout?.start.id.split(':').last ?? 'Screen')
        : screenRoot.name;

    String name(Found one) => prefab != null
        ? one.item.id
        : objectName(
            one.item,
            ref.watch(configProvider).value?.layout,
            ref.watch(nodesProvider).value ?? const [],
            prefabs: ref.watch(prefabsProvider),
          );

    return ListView(
      key: ValueKey('inspector ${prefab?.id}'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        switch (found.length) {
                          0 =>
                            prefab?.name ??
                                (launcher ? 'Launcher' : screenName),
                          1 => name(found.single),
                          final count => '$count selected',
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (found.length == 1 && prefab == null) ...[
                      const SizedBox(width: 8),
                      Flexible(child: IdLabel(found.single.item.id)),
                    ],
                    if (found.isEmpty && prefab != null) ...[
                      const SizedBox(width: 8),
                      Flexible(child: IdLabel(prefab.id)),
                    ],
                  ],
                ),
              ),
              if (found.length == 1 && prefab != null)
                IconButton(
                  tooltip: 'Rename',
                  onPressed: () => renamePart(context, ref, found.single.item),
                  icon: const Icon(Icons.drive_file_rename_outline, size: 20),
                ),
              if (found.isNotEmpty)
                IconButton(
                  tooltip: 'Deselect',
                  onPressed: ref.read(selectionProvider.notifier).clear,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ),
        SwitchListTile(
          dense: true,
          title: const Text('Multi-select'),
          subtitle: const Text('Or hold Ctrl or Shift while clicking'),
          value: ref.watch(selectSeveralProvider),
          onChanged: ref.read(selectSeveralProvider.notifier).set,
        ),
        if (found.isEmpty && prefab == null)
          launcher ? const GlobalProperties() : const ScreenProperties()
        else if (found.isEmpty) ...[
          PrefabDetails(prefab: prefab!),
          if (layout == null ? null : findItems(layout, {prefab.root.id})
              case final root? when root.isNotEmpty)
            SelectedProperties(
              key: ValueKey('root of ${prefab.id}'),
              found: root,
            ),
        ] else
          SelectedProperties(
            key: ValueKey(found.map((one) => one.item.id).join(' ')),
            found: found,
          ),
      ],
    );
  }
}
