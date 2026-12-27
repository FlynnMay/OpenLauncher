import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/controls/dialogs.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/geometry.dart';

const prefabIcon = Icons.view_in_ar_outlined;

final packNameProvider = Provider.family<String, String>((ref, id) {
  final pack = id.substring(0, max(0, id.indexOf(':')));
  return ref.watch(packsProvider).value?.find(pack)?.name ?? pack;
});

final shippedByProvider = Provider.family<String?, String>(
  (ref, id) => ref.watch(shippedPrefabsProvider).containsKey(id)
      ? ref.watch(packNameProvider(id))
      : null,
);

Future<void> _put(BuildContext context, WidgetRef ref, Prefab prefab) =>
    editDocument(context, ref, (doc) => doc.prefab(prefab.id).save(prefab));

void _say(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

Iterable<String> previewed(Prefab prefab) => [
  for (final MapEntry(key: name, value: variable) in prefab.root.vars.entries)
    if (variable.type == VarType.entity &&
        !variable.isConditional &&
        (variable.value == null || variable.value == ''))
      name,
];

final _handedDown = RegExp(r'^\{\{(\w+)\.id\}\}$');

void _leave(WidgetRef ref) {
  ref.read(selectionProvider.notifier).clear();
  if (ref.read(editedPrefabProvider) case final prefab?) {
    ref.read(runtimeVarsProvider.notifier).clear(prefab.root.id);
  }
}

void _enter(WidgetRef ref) {
  final prefab = ref.read(editedPrefabProvider);
  final mode = ref.read(prefabModeProvider);
  if (prefab == null || mode == null) return;
  final runtime = ref.read(runtimeVarsProvider.notifier);
  for (final MapEntry(key: name, value: id) in mode.previews.entries) {
    runtime.set(prefab.root.id, name, id);
  }
}

void openPrefab(WidgetRef ref, String prefabId, {Node? from}) {
  final prefab = ref.read(prefabsProvider)[prefabId];
  if (prefab == null) return;
  final trail = ref.read(prefabTrailProvider);
  final nested = from != null && trail.isNotEmpty;
  final at = trail.indexWhere((mode) => mode.id == prefabId);
  if (nested && at >= 0) return backPrefab(ref, at + 1);
  final nodes = ref.read(nodesProvider).value ?? const <Node>[];
  final placed = ref.read(configProvider).value?.layout.all ?? const [];
  final prefabs = ref.read(prefabsProvider);
  final opensOthers = prefabs.values.any((opened) => opened.card == prefabId);
  final sample =
      nodes
          .where((node) => prefabs[prefabId]?.takes(node.category) ?? false)
          .firstOrNull
          ?.id ??
      (opensOthers
          ? placed
                .where(
                  (node) =>
                      node.isInstance && prefabs[node.prefab]?.card == prefabId,
                )
                .firstOrNull
                ?.id
          : nodes.where((node) => node.inbox).firstOrNull?.id);
  String? held(String name) => switch (from?.vars[name]?.value) {
    final String value when !value.contains('{{') && value.isNotEmpty => value,
    final String value => switch (_handedDown.firstMatch(value)?.group(1)) {
      null => null,
      final outer =>
        trail.lastOrNull?.previews[outer] ??
            switch (ref.read(editedPrefabProvider)?.root.vars[outer]?.value) {
              final String id when id.isNotEmpty => id,
              _ => null,
            },
    },
    _ => null,
  };
  final previews = {
    for (final name in previewed(prefab)) name: ?(held(name) ?? sample),
  };
  _leave(ref);
  ref
      .read(prefabTrailProvider.notifier)
      .open(prefabId, previews: previews, via: from?.id, nested: nested);
  _enter(ref);
}

void backPrefab(WidgetRef ref, int keep) {
  final trail = ref.read(prefabTrailProvider);
  if (keep < 0 || keep >= trail.length) return;
  final via = trail[keep].via;
  _leave(ref);
  ref.read(prefabTrailProvider.notifier).backTo(keep);
  _enter(ref);
  if (via != null) ref.read(selectionProvider.notifier).tap(via, adding: false);
}

void closePrefab(WidgetRef ref) => backPrefab(ref, 0);

void previewWith(WidgetRef ref, String name, String id) {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null) return;
  ref.read(prefabTrailProvider.notifier).preview(name, id);
  ref.read(runtimeVarsProvider.notifier).set(prefab.root.id, name, id);
}

Future<void> newPrefab(BuildContext context, WidgetRef ref) async {
  final name = await askName(context, 'Prefab', title: 'Prefab name');
  if (name == null || name.isEmpty || !context.mounted) return;
  final id = _freePrefabId(ref, name);
  await _put(
    context,
    ref,
    Prefab(
      id: id,
      name: name,
      root: Node.layout(id: 'root', mode: LayoutMode.column),
    ),
  );
  openPrefab(ref, id);
}

Future<void> duplicatePrefab(
  BuildContext context,
  WidgetRef ref,
  Prefab prefab,
) async {
  final name = await askName(
    context,
    '${prefab.name} copy',
    title: 'Prefab name',
  );
  if (name == null || name.isEmpty || !context.mounted) return;
  await _put(
    context,
    ref,
    prefab.copyWith(id: _freePrefabId(ref, name), name: name),
  );
}

Future<void> renamePrefab(
  BuildContext context,
  WidgetRef ref,
  Prefab prefab,
) async {
  final name = await askName(
    context,
    prefab.name,
    title: 'Prefab name',
    does: 'Rename',
  );
  if (name == null || name.isEmpty || !context.mounted) return;
  await _put(context, ref, prefab.copyWith(name: name));
}

Future<void> deletePrefab(
  BuildContext context,
  WidgetRef ref,
  Prefab prefab,
) async {
  final config = ref.read(configProvider).value;
  if (config == null) return;
  if (ref.read(shippedByProvider(prefab.id)) case final pack?) {
    if (!await confirm(
      context,
      'Revert "${prefab.name}" to $pack?',
      'Your changes to it are lost. Its instances follow $pack\'s again.',
      'Revert',
    )) {
      return;
    }
    ref.read(selectionProvider.notifier).clear();
    if (!context.mounted) return;
    await editDocument(context, ref, (doc) => doc.prefab(prefab.id).revert());
    return;
  }
  final prefabs = ref.read(prefabsProvider);
  final after = withoutPrefab(
    config.layout,
    config.prefabs,
    prefabs,
    prefab.id,
  );
  String count(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';
  if (!context.mounted ||
      !await confirm(
        context,
        'Delete "${prefab.name}"?',
        after.instances == 0
            ? 'Nothing uses it.'
            : '${count(after.instances, 'instance')} will be unpacked into '
                  'plain components, keeping the values they had.'
                  '${after.blank == 0 ? '' : ' ${after.blank} could not be '
                            'filled in and will have a blank variable.'}',
        'Delete',
      )) {
    return;
  }
  if (ref.read(prefabModeProvider)?.id == prefab.id) {
    backPrefab(ref, ref.read(prefabTrailProvider).length - 1);
  }
  if (!context.mounted) return;
  await editDocument(context, ref, (doc) => doc.prefab(prefab.id).delete());
}

Future<void> createPrefab(
  BuildContext context,
  WidgetRef ref,
  Found found,
) async {
  final name = await askName(context, 'Prefab', title: 'Prefab name');
  if (name == null || name.isEmpty) return;
  if (!context.mounted) return;
  final prefabId = _freePrefabId(ref, name);
  final size = found.parent.mode == LayoutMode.free
      ? found.item.transform.rectIn(const Size(960, 540)).size.extent
      : null;
  await editDocument(
    context,
    ref,
    (doc) => doc.node(found.item.id).makePrefab(prefabId, name, size: size),
  );
}

Future<void> renamePart(BuildContext context, WidgetRef ref, Node part) async {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null) return;
  if (!prefab.isBase(ref.read(prefabModeProvider)?.variant)) {
    return _say(context, variantsShareStructure);
  }
  final name = await askName(context, part.id, title: 'ID', does: 'Rename');
  final to = slugOf(name ?? '', '');
  if (to.isEmpty || to == part.id || !context.mounted) return;
  if (prefab.root.all.any((other) => other.id == to)) {
    return _say(context, 'Another part of the prefab is called "$to".');
  }
  await editDocument(
    context,
    ref,
    (doc) => doc.prefab(prefab.id).node(part.id).changeId(to),
  );
  if (!context.mounted) return;
  final selection = ref.read(selectionProvider.notifier);
  if (ref.read(selectionProvider).contains(part.id)) {
    selection.tap(to, adding: false);
  }
}

Future<void> addVariant(BuildContext context, WidgetRef ref) async {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null) return;
  final name = await askName(context, 'Variant', title: 'Variant name');
  if (name == null || name.isEmpty || !context.mounted) return;
  final key = freeId(slugOf(name, 'variant'), {...prefab.variants.keys});
  await _put(
    context,
    ref,
    prefab.copyWith(
      variants: {
        if (prefab.variants.isEmpty) 'default': const PrefabVariant('Default'),
        ...prefab.variants,
        key: PrefabVariant(name),
      },
    ),
  );
  ref.read(prefabTrailProvider.notifier).show(key);
}

Future<void> renameVariant(
  BuildContext context,
  WidgetRef ref,
  String key,
) async {
  final prefab = ref.read(editedPrefabProvider);
  final variant = prefab?.variants[key];
  if (prefab == null || variant == null) return;
  final name = await askName(
    context,
    variant.label.isEmpty ? key : variant.label,
    title: 'Variant name',
    does: 'Rename',
  );
  if (name == null || name.isEmpty || !context.mounted) return;
  await _put(
    context,
    ref,
    prefab.copyWith(
      variants: {
        ...prefab.variants,
        key: PrefabVariant(name, variant.overrides),
      },
    ),
  );
}

Future<void> makeDefaultVariant(
  BuildContext context,
  WidgetRef ref,
  String key,
) async {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null || !prefab.variants.containsKey(key)) return;
  final root = prefab.rootAs(key);
  await _put(
    context,
    ref,
    prefab.copyWith(
      root: root,
      variants: {
        key: PrefabVariant(prefab.variants[key]!.label),
        for (final MapEntry(key: other, value: variant)
            in prefab.variants.entries)
          if (other != key)
            other: PrefabVariant(
              variant.label,
              overridesBetween(root, prefab.rootAs(other)) ?? const Overrides(),
            ),
      },
    ),
  );
}

Future<void> deleteVariant(
  BuildContext context,
  WidgetRef ref,
  String key,
) async {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null || key == prefab.defaultVariant) return;
  ref.read(prefabTrailProvider.notifier).show(null);
  await _put(
    context,
    ref,
    prefab.copyWith(variants: {...prefab.variants}..remove(key)),
  );
}

Future<void> revertOverride(
  BuildContext context,
  WidgetRef ref,
  String part, [
  String? section,
  String? key,
]) async {
  final prefab = ref.read(editedPrefabProvider);
  final name = prefab?.variantNamed(ref.read(prefabModeProvider)?.variant);
  final variant = prefab?.variants[name];
  if (prefab == null || variant == null) return;
  await _put(
    context,
    ref,
    prefab.copyWith(
      variants: {
        ...prefab.variants,
        name!: PrefabVariant(
          variant.label,
          key == null
              ? variant.overrides.renamed({part: null})
              : variant.overrides.withValues(part, {
                  key: null,
                }, module: section),
        ),
      },
    ),
  );
}

String _freePrefabId(WidgetRef ref, String name) => freeId(
  slugOf(name, 'prefab'),
  {enabledKey, ...ref.read(prefabsProvider).keys},
);
