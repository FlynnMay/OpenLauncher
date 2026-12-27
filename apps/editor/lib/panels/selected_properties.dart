import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_editor/controls/busy.dart';
import 'package:openlauncher_editor/controls/commit_field.dart';
import 'package:openlauncher_editor/controls/dialogs.dart';
import 'package:openlauncher_editor/controls/id_label.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/modules/module_sections.dart';
import 'package:openlauncher_editor/panels/node_picker.dart';
import 'package:openlauncher_editor/settings/picture_settings.dart';
import 'package:openlauncher_editor/settings/prefab_settings.dart';
import 'package:openlauncher_editor/settings/transform_settings.dart';
import 'package:openlauncher_editor/stage/stage_view.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/view/widgets/node_thumbnail.dart';
import 'package:openlauncher_engine/view/widgets/picture.dart';

class SelectedProperties extends ConsumerWidget {
  const SelectedProperties({super.key, required this.found});

  final List<Found> found;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = {for (final one in found) one.item.id};
    final items = [for (final one in found) one.item];
    final single = items.length == 1 ? items.single : null;
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    void each(void Function(Handle node) how) =>
        editNodes(context, ref, ids, how);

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
        if (single != null &&
            single.isInstance &&
            (nodes.byId(single.handed.firstOrNull)?.inbox ?? false))
          _NodeDetails(nodeId: single.handed.firstOrNull ?? ''),
        if (single != null && handed.length == 1)
          _HandedNode(
            node: handed.values.single,
            onRename: (name) => editNodes(context, ref, [
              handed.keys.single,
            ], (node) => node.rename(name)),
          ),
        Section('Node', [
          if (single != null)
            CommitField(
              label: 'Name',
              value: single.name,
              onChanged: (name) => each((node) => node.rename(name)),
            ),
        ]),
        if (single != null)
          TransformSettings(
            node: single,
            parentSize: () =>
                Stage.sizeOf(found.single.parent.id) ?? const Size(960, 540),
            placedBy: switch (found.single.parent) {
              _ when resolved(single, prefabs).isDocked => 'its dock',
              _ when isRoot => 'each instance',
              final parent when parent.has(layoutModule.name) =>
                "its parent's Layout",
              _ => null,
            },
            onChanged: (transform) => each((node) => node.transform(transform)),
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
            onVariant: (name) => each((node) => node.showVariant(name)),
            onOverride: (part, module, values) => editNodes(context, ref, [
              '${single.id}/$part',
            ], (child) => values.forEach(child.module(module).set)),
            onResetOverrides: () =>
                each((node) => node.setOverrides(const Overrides())),
            onOpen: () => openPrefab(ref, single.prefab!, from: single),
            onUnpack: () => each((node) => node.unpack()),
          ),
        ],
        ModuleSections(
          nodes: items,
          parents: [for (final one in found) one.parent],
          changeEach: each,
          changeDocument: (how) => editDocument(context, ref, how),
          inPrefab: prefab != null,
          exposable: isRoot,
          inOverlay: found.any((one) => one.overlay != null),
          scope: {
            if (single != null)
              for (final container in [
                ?found.single.overlay,
                found.single.parent,
              ])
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
    final api = ref.watch(hostClientProvider);
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final node = nodes.byId(widget.nodeId);
    if (node == null) return const SizedBox.shrink();
    final config = ref.watch(configProvider).value;
    final set = config?.overrides[node.id];
    final given =
        config?.nodes.byId(node.id) ?? Node(id: node.id).overridden(set);
    final picture = given.data[NodePicture.icon];
    final borrowed = nodes.byId(
      NodePicture.borrowedFrom(picture, NodePicture.icon),
    );
    final custom = picture != null;
    Future<void> change(Future<void> Function() how) => whileBusy(how);
    return Section('Source', [
      CommitField(
        label: 'Name',
        value: node.name,
        onChanged: (name) => change(() => setName(context, ref, node.id, name)),
      ),
      if (set?['name'] != null)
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
          final url = await api.upload(file.send);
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

class _HandedNode extends ConsumerWidget {
  const _HandedNode({required this.node, required this.onRename});

  final Node node;
  final void Function(String name) onRename;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(hostClientProvider);
    final file = NodePicture.fileId(node.data[NodePicture.icon]);
    final picture = file == null ? null : api.mediaUrl(file);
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
          final url = await api.upload(file.send);
          if (!context.mounted) return;
          await setNodePicture(context, ref, node.id, url);
        },
        onCleared: picture == null
            ? null
            : () => setNodePicture(context, ref, node.id, null),
      ),
      Wrap(
        spacing: 8,
        children: [
          if (node.isOverlay)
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
                await editNodes(context, ref, [
                  node.id,
                ], (found) => found.remove());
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
