import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_editor/controls/choice_box.dart';
import 'package:openlauncher_editor/controls/number_field.dart';
import 'package:openlauncher_editor/controls/search_box.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

class PrefabBar extends ConsumerWidget {
  const PrefabBar({super.key});

  static const _none = '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefab = ref.watch(editedPrefabProvider);
    if (prefab == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final trail = ref.watch(prefabTrailProvider);
    final prefabs = ref.watch(prefabsProvider);
    String named(PrefabMode step) => prefabs[step.id]?.name ?? step.id;
    final mode = trail.lastOrNull;
    final shown = prefab.variantNamed(mode?.variant);
    final byDefault = shown == prefab.defaultVariant;
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final docked = ref.watch(configProvider).value?.layout.docked ?? const [];
    final pack = ref.watch(shippedByProvider(prefab.id));
    final modified =
        pack != null &&
        (ref
                .watch(configProvider)
                .value
                ?.prefabs
                .any((own) => own.id == prefab.id) ??
            false);
    final previews = ref.watch(
      runtimeVarsProvider.select((all) => all[prefab.root.id] ?? const {}),
    );
    final bar = Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: trail.length < 2
                    ? 'Back to the home screen'
                    : 'Back to ${named(trail[trail.length - 2])}',
                onPressed: () => backPrefab(ref, trail.length - 1),
                icon: const Icon(Icons.arrow_back),
              ),
              TextButton(
                onPressed: () => closePrefab(ref),
                child: const Text('Home screen'),
              ),
              for (final (index, step) in trail.indexed)
                if (index < trail.length - 1) ...[
                  const Icon(Icons.chevron_right, size: 18),
                  TextButton(
                    onPressed: () => backPrefab(ref, index + 1),
                    child: Text(named(step)),
                  ),
                ],
              const Icon(Icons.chevron_right, size: 18),
              const SizedBox(width: 4),
              Text(prefab.name, style: theme.textTheme.titleSmall),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 210,
                child: ChoiceBox<String>(
                  value: shown ?? _none,
                  choices: {
                    if (prefab.variants.isEmpty) _none: 'Default',
                    for (final MapEntry(:key, :value)
                        in prefab.variants.entries)
                      key:
                          '${value.label.isEmpty ? key : value.label}'
                          '${key == prefab.defaultVariant ? ' (default)' : ''}',
                  },
                  onChanged: (key) =>
                      ref.read(prefabTrailProvider.notifier).show(key),
                ),
              ),
              PopupMenuButton<void Function()>(
                tooltip: 'Variants',
                onSelected: (does) => does(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => addVariant(context, ref),
                    child: const Text('Add variant'),
                  ),
                  if (shown != null)
                    PopupMenuItem(
                      value: () => renameVariant(context, ref, shown),
                      child: const Text('Rename'),
                    ),
                  if (shown != null && !byDefault) ...[
                    PopupMenuItem(
                      value: () => makeDefaultVariant(context, ref, shown),
                      child: const Text('Make default'),
                    ),
                    PopupMenuItem(
                      value: () => deleteVariant(context, ref, shown),
                      child: const Text('Delete'),
                    ),
                  ],
                ],
              ),
            ],
          ),
          for (final name in previewed(prefab))
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Text('Preview $name with', style: theme.textTheme.bodySmall),
                SizedBox(
                  width: 190,
                  child: SearchBox(
                    value: switch (previews[name]) {
                      final String id => id,
                      _ => null,
                    },
                    hint: 'Nothing',
                    groups: {
                      'Entities': {
                        for (final node in nodes) node.id: node.name,
                      },
                      'Docked': {
                        for (final container in docked)
                          container.id: container.name.isEmpty
                              ? container.id
                              : container.name,
                      },
                    },
                    onChanged: (id) => previewWith(ref, name, id),
                  ),
                ),
              ],
            ),
          SizedBox(
            width: 250,
            child: NumberField(
              label: 'Cell height',
              value: mode?.height,
              min: LayoutModule.minRowHeight.round(),
              max: LayoutModule.maxRowHeight.round(),
              step: 4,
              placeholder: 'Auto',
              start: LayoutModule.barRowHeight.round(),
              onChanged: (height) => ref
                  .read(prefabTrailProvider.notifier)
                  .drawAt(height.toDouble()),
              onCleared: mode?.height == null
                  ? null
                  : () => ref.read(prefabTrailProvider.notifier).drawAt(null),
            ),
          ),
          if (modified)
            TextButton(
              onPressed: () => deletePrefab(context, ref, prefab),
              child: Text('Modified · Revert to $pack'),
            ),
        ],
      ),
    );
    return bar;
  }
}
