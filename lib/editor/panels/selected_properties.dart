import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/editor/editing/editing.dart';
import 'package:openlauncher/editor/modules/modules.dart';
import 'package:openlauncher/editor/panels/node_picker.dart';
import 'package:openlauncher/editor/settings/settings.dart';
import 'package:openlauncher/editor/stage/stage.dart';
import 'package:openlauncher/editor/tv/tv.dart';
import 'package:openlauncher/features/home/node_thumbnail.dart';
import 'package:openlauncher/features/home/picture.dart';
import 'package:openlauncher_domain/commands/commands.dart';
import 'package:openlauncher_domain/slice/slice.dart';

/// Settings of the selection. With several selected, only shared settings
/// show and changes apply to all.
class SelectedProperties extends ConsumerWidget {
  const SelectedProperties({super.key, required this.found});

  final List<Found> found;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = {for (final one in found) one.item.id};
    final items = [for (final one in found) one.item];
    final single = items.length == 1 ? items.single : null;
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    void edit(List<SliceOp> ops) =>
        editNodes(context, ref, {for (final id in ids) id: ops});

    // In an open prefab: the prefab, the variant shown when its edits are
    // overrides, and whether the selection is the prefab's root.
    final prefab = ref.watch(editedPrefabProvider);
    final shown = ref.watch(prefabModeProvider)?.variant;
    final variant = prefab == null || prefab.isBase(shown)
        ? null
        : prefab.variants[prefab.variantNamed(shown)];
    final isRoot = prefab != null && single?.id == prefab.root.id;
    final prefabs = ref.watch(prefabsProvider);
    final handed = ref.watch(selectedHandedProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (single != null && variant != null)
          Section('Variant overrides', [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'What "${variant.label}" changes here. Other edits made '
                'now are added to it.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            OverrideList(
              set: variant.overrides[single.id] ?? const {},
              onReverted: (module, key) =>
                  revertOverride(context, ref, single.id, module, key),
            ),
          ]),
        // Name and picture apply to auto-placed entities (apps, inputs) only.
        if (single != null &&
            single.isInstance &&
            (nodes.byId(single.handed.firstOrNull)?.inbox ?? false))
          _NodeDetails(nodeId: single.handed.firstOrNull ?? ''),
        if (single != null && handed.length == 1)
          _HandedNode(
            node: handed.values.single,
            onRename: (name) => editNodes(context, ref, {
              handed.keys.single: [SetName(name)],
            }),
          ),
        Section('Node', [
          if (single != null)
            CommitField(
              label: 'Name',
              value: single.name,
              onChanged: (name) => edit([SetName(name)]),
            ),
        ]),
        if (single != null)
          TransformSettings(
            node: single,
            parentSize: () =>
                Stage.sizeOf(found.single.parent.id) ?? const Size(960, 540),
            placedBy: switch (found.single.parent) {
              _ when resolved(single, prefabs).isDocked => 'its Dock',
              _ when isRoot => 'each instance',
              final parent when parent.has(layoutModule.name) =>
                "its parent's Layout",
              _ => null,
            },
            onChanged: (transform) => edit([SetTransform(transform)]),
          ),
        if (single != null && single.isInstance) ...[
          if (found.single.parent.prefabRules.containsKey(single.prefab))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Its parent has a rule for this prefab, which overrides '
                'what is set here.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          InstanceSettings(
            prefabs: prefabs,
            item: single,
            onVariant: (name) => edit([SetVariant(name)]),
            onOverride: (part, module, values) => runCommand(
              context,
              ref,
              EditSlice([
                SliceEdit(
                  prefab == null
                      ? LayoutAddress.child(single.id, part)
                      : addressOf(ref, '${single.id}/$part'),
                  [
                    for (final MapEntry(:key, :value) in values.entries)
                      SetField(module, key, value),
                  ],
                ),
              ]),
            ),
            onResetOverrides: () => runCommand(
              context,
              ref,
              EditSlice([
                SliceEdit(addressOf(ref, single.id), [SetOverrides(const {})]),
              ]),
            ),
            onOpen: () => openPrefab(ref, single.prefab!, from: single),
            onUnpack: () => edit(const [Unpack()]),
          ),
        ],
        ModuleSections(
          nodes: items,
          parents: [for (final one in found) one.parent],
          send: (opsByNode) => editNodes(context, ref, opsByNode),
          onCommand: (command) => runCommand(context, ref, command),
          inPrefab: prefab != null,
          exposable: isRoot,
          inDock: found.any((one) => one.dock != null),
          // What the nodes around it hand down.
          scope: {
            if (single != null)
              for (final container in [?found.single.dock, found.single.parent])
                for (final MapEntry(:key, :value) in container.vars.entries)
                  if (value.access != NodeAccess.private) key: value,
          },
        ),
        if (!isRoot)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => removeSelected(context, ref),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove'),
                ),
                // A container or primitive on the screen can be saved for
                // reuse.
                if (single != null &&
                    prefab == null &&
                    !single.isInstance &&
                    !single.all.any((part) => part.isDocked))
                  OutlinedButton.icon(
                    onPressed: () => createPrefab(context, ref, found.single),
                    icon: const Icon(prefabIcon),
                    label: const Text('Create prefab'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// An entity's name and picture.
class _NodeDetails extends ConsumerStatefulWidget {
  const _NodeDetails({required this.nodeId});

  final String nodeId;

  @override
  ConsumerState<_NodeDetails> createState() => _NodeDetailsState();
}

class _NodeDetailsState extends ConsumerState<_NodeDetails>
    with Busy<_NodeDetails> {
  @override
  Widget build(BuildContext context) {
    final api = ref.watch(tvApiProvider);
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final node = nodes.byId(widget.nodeId);
    if (node == null) return const SizedBox.shrink();
    final config = ref.watch(configProvider).value;
    final from = config?.iconSources[node.id];
    final borrowed = nodes.byId(from);
    final custom =
        from != null || (config?.iconOverrides.containsKey(node.id) ?? false);
    Future<void> change(Future<void> Function() how) => whileBusy(how);
    return Section('Source', [
      CommitField(
        label: 'Name',
        value: node.name,
        // Empty restores the device's name.
        onChanged: (name) => change(() => setName(context, ref, node.id, name)),
      ),
      if (config?.names.containsKey(node.id) ?? false)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: busy
                ? null
                : () => change(() => setName(context, ref, node.id, null)),
            child: const Text('Reset name'),
          ),
        ),
      PictureSettings(
        picture: NodeThumbnail(node: node, padding: 10),
        clearLabel: 'Reset picture',
        onPicked: (file) async {
          final url = await api.upload(file);
          await change(() => setIconOverride(context, ref, node.id, url));
        },
        onCleared: custom
            ? () => change(() => setIconOverride(context, ref, node.id, null))
            : null,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: busy
              ? null
              : () async {
                  final from = await pickNode(
                    context,
                    title: 'Use picture from',
                    nodes: [
                      for (final other in nodes)
                        // Only entities that have pictures.
                        if (other.id != node.id && other.inbox) other,
                    ],
                  );
                  if (from != null) {
                    await change(
                      () => setIconSource(context, ref, node.id, from.id),
                    );
                  }
                },
          icon: const Icon(Icons.collections_outlined),
          label: Text(
            borrowed == null
                ? 'Use picture from…'
                : 'Picture from ${borrowed.name}',
          ),
        ),
      ),
    ]);
  }
}

/// A folder's name and picture.
/// The node an instance is handed, as a card shows it: its name and picture,
/// and ways to open it, select it or delete it.
class _HandedNode extends ConsumerWidget {
  const _HandedNode({required this.node, required this.onRename});

  final Node node;
  final void Function(String name) onRename;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(tvApiProvider);
    final key = Layout.pictureKey(node.id);
    final picture = ref.watch(configProvider).value?.iconOverrides[key];
    return Section('Handed node', [
      Align(alignment: Alignment.centerLeft, child: IdLabel(node.id)),
      CommitField(label: 'Name', value: node.name, onChanged: onRename),
      PictureSettings(
        picture: picture == null
            ? null
            : Image(image: pictureAt(picture), fit: BoxFit.cover),
        empty: 'Preview of contents',
        clearLabel: 'Reset picture',
        onPicked: (file) async {
          final url = await api.upload(file);
          if (!context.mounted) return;
          await setIconOverride(context, ref, key, url);
        },
        onCleared: picture == null
            ? null
            : () => setIconOverride(context, ref, key, null),
      ),
      Wrap(
        spacing: 8,
        children: [
          if (node.offCells)
            OutlinedButton.icon(
              onPressed: () => TvScreen.openDocked(node.id),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open'),
            ),
          TextButton(
            onPressed: () => ref
                .read(selectionProvider.notifier)
                .tap(node.id, adding: false),
            child: const Text('Select'),
          ),
          TextButton.icon(
            onPressed: () async {
              if (await sureToRemove(
                    context,
                    'Delete ${node.name.isEmpty ? 'it' : node.name}?',
                    'Delete',
                  ) &&
                  context.mounted) {
                ref.read(selectionProvider.notifier).clear();
                await runEdits(context, ref, [
                  SliceEdit(addressOf(ref, node.id), const [RemoveNode()]),
                ]);
              }
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
        ],
      ),
    ]);
  }
}
