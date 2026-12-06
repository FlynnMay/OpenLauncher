import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher/core/operations/operations_registry.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/core/variables/variables.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/editor/editing/dragging.dart';
import 'package:openlauncher/editor/editing/history.dart';
import 'package:openlauncher/editor/editing/prefab_mode.dart';
import 'package:openlauncher/editor/editing/selection.dart';
import 'package:openlauncher/editor/tv/tv_api.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';

/// Node [id] of what is being edited: on the screens, or in the open prefab
/// as the shown variant has it.
Handle nodeOf(Document doc, WidgetRef ref, String id) {
  final prefab = ref.read(editedPrefabProvider);
  if (prefab == null) return doc.node(id);
  final shown = ref.read(prefabModeProvider)?.variant;
  final edited = doc
      .prefab(prefab.id)
      .variant(prefab.isBase(shown) ? null : prefab.variantNamed(shown));
  return id == prefab.root.id ? edited.root : edited.node(id);
}

/// Makes [how] on a copy of the document and has the TV do what it recorded,
/// so its rules hold and its other editors are not overwritten; undo is the
/// TV's. A refusal is shown, not thrown.
Future<void> editDocument(
  BuildContext context,
  WidgetRef ref,
  void Function(Document doc) how,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final document = await ref.read(documentProvider.future);
    await ref.read(commandsProvider).change(document, how);
  } on EditRefused catch (refused) {
    messenger.showSnackBar(SnackBar(content: Text(refused.message)));
  } on Object catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Could not save: $error')));
    ref.invalidate(configProvider);
  }
}

/// Makes [how] on each of the nodes [ids], as one step.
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

/// Runs the launcher operation [name] and shows what it answers.
Future<void> runLauncher(
  BuildContext context,
  WidgetRef ref,
  String name, [
  Map<String, Object?> args = const {},
]) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await ref
      .read(operationsRegistryProvider)[name]
      ?.run(OperationRun(args));
  if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
}

/// Sets settings to whole new values, as the editor holds them: a picture
/// by its address on the TV is sent as the id of its file.
Future<void> setSettings(
  BuildContext context,
  WidgetRef ref,
  Map<String, Object?> values,
) => editDocument(
  context,
  ref,
  (doc) => TvApi.withMediaIds(values).forEach(doc.set),
);

/// Changes the config by [how], and sets the settings that came out
/// different, each to its whole new value.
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

/// Calls node [id] [name]; none, or empty, puts back the pack's name.
Future<void> setName(
  BuildContext context,
  WidgetRef ref,
  String id,
  String? name,
) {
  final trimmed = name?.trim() ?? '';
  return _changeNode(context, ref, id, name: trimmed.isEmpty ? null : trimmed);
}

/// Gives [id] the picture at [url], shown full frame; none puts back its
/// own. It stops borrowing another's.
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
        : NodePicture.file(TvApi.mediaIdOf(url)),
    NodePicture.shape: url == null ? null : NodePicture.banner,
  },
);

/// Makes [id] show the picture of [from]; none puts back its own.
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

/// Gives node [id] on a screen the picture at [url]; none takes it away.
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
        url == null ? null : {'value': NodePicture.file(TvApi.mediaIdOf(url))},
      ),
);

/// Names node [id] and sets its [pictures]: the user's own node itself, an
/// override on a pack's. A null value puts back what it was.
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

/// Why [dragged] cannot go into container [containerId] of what is being
/// edited, or null.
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

/// Places what was dragged, or reports why it cannot go there. A new
/// instance its card opens is named first.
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
    // Point the card at its final id.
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
    // A node already there is moved: cut, then put.
    if (exists) nodeOf(doc, ref, placed.id).remove();
    nodeOf(doc, ref, drop.before ?? drop.container).paste(
      NodeClip(placed, cut: exists),
      where: drop.before == null ? Where.into : Where.before,
      x: drop.x,
      y: drop.y,
      rect: drop.rect,
      size: drop.size,
    );
    // The container a new card opens is docked on the startup screen.
    if (docked != null) {
      nodeOf(doc, ref, layout.start.root.id).paste(NodeClip(docked));
    }
  });
}

/// Docks a container made from [template] to [edge] if none is, and selects it,
/// which holds it open.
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

/// Docks a container made from [template] to the first free edge.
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
  // Still selected when the change is recorded, so undo selects them again.
  await editNodes(context, ref, ids, (node) => node.remove());
  ref.read(selectionProvider.notifier).clear();
}

/// Undoes the last change, or redoes the last one undone.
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
