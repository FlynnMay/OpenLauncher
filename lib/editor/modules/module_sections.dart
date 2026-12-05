import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/core/variables/variables.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/editor/editing/editing.dart';
import 'package:openlauncher/editor/modules/module_edit_context.dart';
import 'package:openlauncher/editor/modules/module_editors.dart';
import 'package:openlauncher_domain/edits/edits.dart';

/// A section per module the selected nodes all have, in registry order, then
/// a way to add one. Sizing shows whenever their parents lay them out.
class ModuleSections extends ConsumerWidget {
  const ModuleSections({
    super.key,
    required this.nodes,
    required this.parents,
    required this.changeEach,
    this.changeDocument,
    this.inPrefab = false,
    this.exposable = false,
    this.inOverlay = false,
    this.scope = const {},
  });

  /// As saved.
  final List<Node> nodes;

  /// Their parents; none for a screen's root.
  final List<Node> parents;

  /// Makes [how] on each of the nodes, as one step.
  final void Function(void Function(Handle node) how) changeEach;

  /// Makes [how] on the document, for what is not a change to the nodes.
  final void Function(void Function(Document doc) how)? changeDocument;
  final bool inPrefab, exposable, inOverlay;
  final Variables scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefabs = ref.watch(prefabsProvider);
    final drawn = [for (final node in nodes) resolved(node, prefabs)];
    final laidOut =
        parents.isNotEmpty &&
        parents.every((parent) => parent.has(layoutModule.name)) &&
        !drawn.any((node) => node.isOverlay);
    ModuleEdit edit(ModuleType type) => ModuleEdit(
      type: type,
      nodes: nodes,
      parents: parents,
      changeEach: changeEach,
      changeDocument: changeDocument,
      prefabs: prefabs,
      inPrefab: inPrefab,
      exposable: exposable,
      inOverlay: inOverlay,
      scope: scope,
    );
    final shown = [
      for (final type in moduleTypes)
        if (type.mandatory ||
            drawn.every((node) => node.added(type.name)) ||
            type.inLayout && laidOut)
          type,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in shown) ModuleSection(edit(type)),
        _AddModule(
          offered: [
            for (final type in moduleTypes)
              if (_offered(type, drawn)) type,
          ],
          onAdded: (type) =>
              changeEach((node) => node.module(type.name).addModule()),
        ),
      ],
    );
  }

  /// Whether Add module offers [type] for nodes drawn as [drawn].
  bool _offered(ModuleType type, List<Node> drawn) =>
      !type.inLayout &&
      !type.mandatory &&
      switch (type.use) {
        ModuleUse.anywhere => true,
        ModuleUse.inPrefab => inPrefab,
        ModuleUse.onScreen => !inPrefab,
        ModuleUse.screenRoot => !inPrefab && parents.isEmpty,
        ModuleUse.generated => false,
      } &&
      !drawn.any((node) => node.added(type.name)) &&
      // One visual each.
      !(type.visual &&
          drawn.any(
            (node) => visualModules.any((visual) => node.added(visual.name)),
          ));
}

/// One module's section: a switch, a menu to remove it, and its fields.
class ModuleSection extends StatelessWidget {
  const ModuleSection(this.edit, {super.key});

  final ModuleEdit edit;

  @override
  Widget build(BuildContext context) {
    final type = edit.type;
    final theme = Theme.of(context);
    final on = shared(edit.on);
    // An instance cannot take away what its prefab gives, only switch it
    // off.
    final added = edit.drawn.every((node) => node.added(type.name));
    final removable =
        edit.nodes.every((node) => node.added(type.name)) &&
        edit.nodes.every(
          (node) =>
              !node.isInstance ||
              type.instanceOwned ||
              !resolved(
                node.withModule(type.name, null),
                edit.prefabs,
              ).added(type.name),
        );
    final needed = {for (final node in edit.nodes) ...needing(node, type)};
    final body = editModule(edit);
    return Section(
      type.label,
      leading: added && !type.mandatory
          ? Checkbox(
              value: on,
              tristate: on == null,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (_) => edit.switchTo(on: on != true),
            )
          : null,
      trailing: added && !type.mandatory
          ? PopupMenuButton<VoidCallback>(
              tooltip: 'Module menu',
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (does) => does(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  enabled: removable && needed.isEmpty,
                  value: edit.remove,
                  child: Text(switch ((removable, needed)) {
                    (false, _) => 'Remove (its prefab gives it)',
                    (_, final needed) when needed.isNotEmpty =>
                      'Remove (${needed.join(', ')} needs it)',
                    _ => 'Remove module',
                  }),
                ),
                if (edit.own.isNotEmpty)
                  PopupMenuItem(
                    value: () => edit.revertAll(edit.own.toList()),
                    child: const Text('Revert to prefab'),
                  ),
              ],
            )
          : null,
      [
        if (on == false) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Switched off: kept, but it does nothing.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          IgnorePointer(
            child: Opacity(
              opacity: 0.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: body,
              ),
            ),
          ),
        ] else
          ...body,
      ],
    );
  }
}

/// A search over the modules the nodes can take.
class _AddModule extends StatelessWidget {
  const _AddModule({required this.offered, required this.onAdded});

  final List<ModuleType> offered;
  final void Function(ModuleType type) onAdded;

  @override
  Widget build(BuildContext context) {
    if (offered.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: SearchBox(
        // Empty again once one is added.
        key: ValueKey(offered.map((type) => type.name).join(' ')),
        value: null,
        hint: 'Add module',
        groups: {
          'Draws': {
            for (final type in offered)
              if (type.visual) type.name: type.label,
          },
          'Behaviour': {
            for (final type in offered)
              if (!type.visual) type.name: type.label,
          },
        }..removeWhere((_, choices) => choices.isEmpty),
        onChanged: (name) => onAdded(moduleNamed(name)!),
      ),
    );
  }
}
