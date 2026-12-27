import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/controls/dialogs.dart';
import 'package:openlauncher_editor/editing/dragging.dart';
import 'package:openlauncher_editor/editing/history.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/document.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_links/host_client.dart';

Handle nodeOf(Document doc, WidgetRef ref, String id) {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null) return doc.node(id);
  final shown = ref.read(prefabModeProvider)?.variant;
  final edited = doc
      .prefab(prefab.id)
      .variant(prefab.isBase(shown) ? null : prefab.variantNamed(shown));
  return id == prefab.root.id ? edited.root : edited.node(id);
}

Future<void> editDocument(
  BuildContext context,
  WidgetRef ref,
  void Function(Document doc) how,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final document = await ref.read(documentProvider.future);
    await ref.read(hostLinkProvider).change(document, how);
  } on EditRefused catch (refused) {
    messenger.showSnackBar(SnackBar(content: Text(refused.message)));
  } on Object catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Could not save: $error')));
    ref.invalidate(configProvider);
  }
}

Future<void> editNodes(
  BuildContext context,
  WidgetRef ref,
  Iterable<String> ids,
  void Function(Handle node) how,
) => editDocument(context, ref, (doc) {
  for (final id in ids) {
    how(nodeOf(doc, ref, id));
  }
});

Future<void> runLauncher(
  BuildContext context,
  WidgetRef ref,
  String name, [
  Map<String, Object?> args = const {},
]) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await ref
      .read(operationsProvider)[name]
      ?.run(OperationRun(args));
  if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
}

Future<void> setSettings(
  BuildContext context,
  WidgetRef ref,
  Map<String, Object?> values,
) => editDocument(
  context,
  ref,
  (doc) => HostClient.withMediaIds(values).forEach(doc.set),
);

Future<void> changeSettings(
  BuildContext context,
  WidgetRef ref,
  LauncherConfig Function(LauncherConfig config) how,
) {
  final config = ref.read(configProvider).value;
  if (config == null) return Future.value();
  final was = config.open, now = how(config).open;
  return setSettings(context, ref, {
    for (final key in LauncherConfig.openKeys)
      if (jsonEncode(now[key]) != jsonEncode(was[key])) key: now[key],
  });
}

Future<void> setName(
  BuildContext context,
  WidgetRef ref,
  String id,
  String? name,
) {
  final trimmed = name?.trim() ?? '';
  return _changeNode(context, ref, id, name: trimmed.isEmpty ? null : trimmed);
}

Future<void> setIconOverride(
  BuildContext context,
  WidgetRef ref,
  String id,
  String? url,
) => _changeNode(
  context,
  ref,
  id,
  pictures: {
    NodePicture.icon: url == null
        ? null
        : NodePicture.file(HostClient.mediaIdOf(url)),
    NodePicture.shape: url == null ? null : NodePicture.banner,
  },
);

Future<void> setIconSource(
  BuildContext context,
  WidgetRef ref,
  String id,
  String? from,
) => _changeNode(
  context,
  ref,
  id,
  pictures: {
    for (final key in const [NodePicture.icon, NodePicture.shape])
      key: from == null ? null : NodePicture.borrowed(from, key),
  },
);

Future<void> setNodePicture(
  BuildContext context,
  WidgetRef ref,
  String id,
  String? url,
) => editNodes(
  context,
  ref,
  [id],
  (node) => node
      .module(variablesModule.name)
      .set(
        NodePicture.icon,
        url == null
            ? null
            : {'value': NodePicture.file(HostClient.mediaIdOf(url))},
      ),
);

Future<void> _changeNode(
  BuildContext context,
  WidgetRef ref,
  String id, {
  String? name,
  Map<String, Object?> pictures = const {},
}) {
  final own = ref.read(configProvider).value?.nodes.byId(id);
  if (own != null) {
    final vars = {...own.vars};
    for (final MapEntry(:key, :value) in pictures.entries) {
      if (value == null) {
        vars.remove(key);
      } else {
        vars[key] = Variable(value, access: NodeAccess.public);
      }
    }
    final changed = own.withVars(vars);
    return changeSettings(
      context,
      ref,
      (config) => config.copyWith(
        nodes: [
          for (final node in config.nodes)
            node.id == id
                ? (name == null ? changed : changed.withLabel(name))
                : node,
        ],
      ),
    );
  }
  return editDocument(context, ref, (doc) {
    if (name != null || pictures.isEmpty) doc.override(id, {'name': name});
    if (pictures.isNotEmpty) {
      doc.override(id, {
        for (final MapEntry(:key, :value) in pictures.entries)
          key: value == null ? null : {'value': value},
      }, variablesModule.name);
    }
  });
}

String? whyNot(WidgetRef ref, Dragged dragged, String containerId) {
  final layout = ref.read(editedLayoutProvider);
  if (layout == null) return 'Nothing to add it to.';
  final prefab = ref.read(editedPrefabProvider);
  if (prefab != null) {
    if (dragged.docking || dragged.opens != null) {
      return 'A prefab cannot hold something new that docks.';
    }
    if (containerId == prefabStageId && dragged.item.id != prefab.root.id) {
      return 'Drop it inside the prefab.';
    }
    final prefabs = ref.read(prefabsProvider);
    if (dragged.item.all.any(
      (part) =>
          part.isInstance && holdsPrefab(part.prefab!, prefab.id, prefabs),
    )) {
      return 'A prefab cannot contain itself.';
    }
  }
  return refusal(layout, dragged.item, containerId);
}

Future<void> placeDragged(
  BuildContext context,
  WidgetRef ref,
  Dragged dragged,
  Drop drop,
) async {
  final layout = ref.read(editedLayoutProvider);
  if (layout == null) return;
  if (whyNot(ref, dragged, drop.container) case final reason?) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
    return;
  }
  var opens = dragged.opens, item = dragged.item;
  if (opens != null) {
    final name = await askName(context, opens.name);
    if (name == null || !context.mounted) return;
    opens = opens
        .withId(layout.containerIdFor(name, 'layout'))
        .copyWith(name: name);
    item = item
        .copyWith(id: freeId(slugOf(name), {...layout.itemIds, opens.id}))
        .withVars({
          for (final MapEntry(key: name, value: variable) in item.vars.entries)
            name: variable.type == VarType.entity
                ? Variable(opens.id, type: VarType.entity)
                : variable,
        });
  }
  final exists = findItems(layout, {item.id}).isNotEmpty;
  final placed = item;
  final docked = opens;
  await editDocument(context, ref, (doc) {
    if (exists) nodeOf(doc, ref, placed.id).remove();
    nodeOf(doc, ref, drop.before ?? drop.container).paste(
      NodeClip(placed, cut: exists),
      where: drop.before == null ? Where.into : Where.before,
      x: drop.x,
      y: drop.y,
      rect: drop.rect,
      size: drop.size,
    );
    if (docked != null) {
      nodeOf(doc, ref, layout.start.root.id).paste(NodeClip(docked));
    }
  });
}

Future<void> dockPrefab(
  BuildContext context,
  WidgetRef ref,
  String edge,
  Prefab template,
) async {
  final before = ref.read(editedLayoutProvider);
  if (before == null) return;
  final existing = dockedOn(before, edge);
  final id = existing?.id ?? before.containerIdFor(edge);
  if (existing == null) {
    await editDocument(
      context,
      ref,
      (doc) => nodeOf(
        doc,
        ref,
        before.start.root.id,
      ).paste(NodeClip(dockedInstance(template, id, dock: edge))),
    );
  }
  if (!context.mounted) return;
  ref.read(selectionProvider.notifier).tap(id, adding: false);
}

Future<void> dockPrefabSomewhere(
  BuildContext context,
  WidgetRef ref,
  Prefab template,
) async {
  final layout = ref.read(configProvider).value?.layout;
  if (layout == null) return;
  if (freeEdges(layout).firstOrNull case final edge?) {
    await dockPrefab(context, ref, edge, template);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Every edge has something docked already.')),
    );
  }
}

Future<void> removeDragged(
  BuildContext context,
  WidgetRef ref,
  Dragged dragged,
) => editNodes(context, ref, [dragged.item.id], (node) => node.remove());

Future<void> removeSelected(BuildContext context, WidgetRef ref) async {
  final ids = ref.read(selectionProvider);
  if (ids.isEmpty) return;
  await editNodes(context, ref, ids, (node) => node.remove());
  ref.read(selectionProvider.notifier).clear();
}

Future<void> stepHistory(
  BuildContext context,
  WidgetRef ref, {
  required bool back,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final history = ref.read(historyProvider.notifier);
  try {
    await (back ? history.undo() : history.redo());
  } on EditRefused catch (refused) {
    messenger.showSnackBar(SnackBar(content: Text(refused.message)));
  } on Object catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Could not save: $error')));
  }
}
