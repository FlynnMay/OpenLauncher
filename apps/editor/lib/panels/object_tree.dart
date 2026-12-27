import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/dialogs.dart';
import 'package:openlauncher_editor/controls/tree_view.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/settings/dock_settings.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';

String containerName(Node container) {
  final title = container.name.contains('{{') ? '' : container.name;
  if (title.isNotEmpty) return title;
  return switch (container.dock) {
    final dock? => '${barName(dock)} dock',
    null when container.has(layoutModule.name) => 'Layout',
    null => 'Empty',
  };
}

String objectName(
  Node item,
  Layout? layout,
  List<Node> nodes, {
  Map<String, Prefab> prefabs = const {},
}) {
  if (item.isInstance) {
    if (item.name.isNotEmpty && !item.name.contains('{{')) return item.name;
    final handed = item.handed.firstOrNull;
    if (nodes.byId(handed)?.name case final label?) return label;
    if (layout?.node(handed ?? '') case final node? when node.id != item.id) {
      return objectName(node, layout, nodes, prefabs: prefabs);
    }
    final name = prefabs[item.prefab]?.name ?? 'Prefab';
    return switch (item.edge) {
      final edge? => '$name · ${barName(edge.name)}',
      null => name,
    };
  }
  if (item.isContainer) return containerName(item);
  return item.name.isNotEmpty && !item.name.contains('{{')
      ? item.name
      : item.visual?.label ?? 'Node';
}

IconData objectIcon(Node item) => item.isInstance
    ? prefabIcon
    : !item.isContainer
    ? Icons.widgets_outlined
    : item.edge != null
    ? Icons.view_sidebar_outlined
    : item.isDocked
    ? Icons.folder_open_outlined
    : item.isOverlay
    ? Icons.layers_outlined
    : Icons.dashboard_outlined;

class ObjectTree extends ConsumerWidget {
  const ObjectTree({super.key});

  static const _screen = 'screen:';
  static const _launcher = 'launcher:', _screens = 'screens:';

  static Widget _icon(IconData icon) => Icon(icon, size: 16);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(editedLayoutProvider);
    if (layout == null) return const SizedBox.shrink();
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final selection = ref.watch(selectionProvider);
    final prefab = ref.watch(editedPrefabProvider);
    final prefabs = ref.watch(prefabsProvider);
    final real = ref.watch(configProvider).value?.layout;
    final theme = Theme.of(context);

    late List<TreeNode<String>> Function(Node container) under;
    List<TreeNode<String>> listed(Node container) => [
      for (final item in container.children)
        TreeNode(
          id: item.id,
          value: item.id,
          label: prefab != null
              ? item.id
              : objectName(item, layout, nodes, prefabs: prefabs),
          leading: item.isInstance
              ? Tooltip(
                  message:
                      'Prefab: ${prefabs[item.prefab]?.name ?? item.prefab}',
                  child: Icon(
                    prefabIcon,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                )
              : _icon(objectIcon(item)),
          trailing: prefab == null
              ? null
              : Text(
                  '${objectName(item, real, nodes, prefabs: prefabs)}'
                  '${item.hidden ? ' · hidden' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
          children: under(item),
        ),
    ];
    under = (container) =>
        container.isInstance && container.children.length == 1
        ? listed(container.children.single)
        : listed(container);

    if (prefab != null) {
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          TreeView<String>.pick(
            nodes: under(layout.start.root),
            picked: selection,
            onPicked: ref.read(selectionProvider.notifier).press,
          ),
        ],
      );
    }

    final shown = ref.watch(currentScreenProvider)?.id;
    final startup = real?.startup;
    final launcher = ref.watch(inspectLauncherProvider);
    final nothing = selection.isEmpty;

    void showScreen(String id) {
      if (id != shown) ref.read(shownScreensProvider.notifier).open(id);
    }

    String screenName(Screen screen) => screen.root.name.isNotEmpty
        ? screen.root.name
        : screen.id.split(':').last;

    Widget screenMenu(Screen screen) => PopupMenuButton<String>(
      tooltip: 'Screen',
      iconSize: 18,
      padding: EdgeInsets.zero,
      onSelected: (choice) async {
        switch (choice) {
          case 'rename':
            final name = await askName(
              context,
              screen.root.name,
              title: 'Screen name',
              does: 'Rename',
            );
            if (name != null && context.mounted) {
              await runLauncher(context, ref, 'launcher://screen/rename', {
                'id': screen.id,
                'name': name,
              });
            }
          case 'duplicate':
            await runLauncher(context, ref, 'launcher://screen/duplicate', {
              'id': screen.id,
            });
          case 'startup':
            await runLauncher(context, ref, 'launcher://screen/startup', {
              'id': screen.id,
              'remember': startup?.remember ?? false,
            });
          case 'remove':
            if (await confirm(
                  context,
                  'Delete ${screenName(screen)}?',
                  'The screen and everything on it go; Undo brings them back.',
                  'Delete',
                ) &&
                context.mounted) {
              await runLauncher(context, ref, 'launcher://screen/remove', {
                'id': screen.id,
              });
            }
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'rename', child: Text('Rename')),
        const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
        const PopupMenuItem(value: 'startup', child: Text('Set as startup')),
        const PopupMenuItem(value: 'remove', child: Text('Delete')),
      ],
    );

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        TreeView<String>.pick(
          nodes: [
            TreeNode(
              id: _launcher,
              value: _launcher,
              label: 'Launcher',
              leading: _icon(Icons.settings_outlined),
            ),
            TreeNode(
              id: _screens,
              label: 'Screens',
              leading: _icon(Icons.collections_outlined),
              trailing: IconButton(
                tooltip: 'Add a screen',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                onPressed: () => runLauncher(
                  context,
                  ref,
                  'launcher://screen/add',
                  {'name': 'Screen ${layout.screens.length + 1}'},
                ),
                icon: const Icon(Icons.add),
              ),
              children: [
                for (final screen in layout.screens)
                  TreeNode(
                    id: '$_screen${screen.id}',
                    value: '$_screen${screen.id}',
                    label: screenName(screen),
                    leading: _icon(
                      screen.id == startup?.screen
                          ? Icons.star
                          : screen.id == shown
                          ? Icons.circle
                          : Icons.circle_outlined,
                    ),
                    trailing: screenMenu(screen),
                    children: under(screen.root),
                  ),
              ],
            ),
          ],
          picked: {
            ...selection,
            if (nothing && launcher) _launcher,
            if (nothing && !launcher && shown != null) '$_screen$shown',
          },
          onPicked: (value) {
            final inspect = ref.read(inspectLauncherProvider.notifier);
            if (value == _launcher) {
              inspect.set(true);
              ref.read(selectionProvider.notifier).clear();
            } else if (value.startsWith(_screen)) {
              inspect.set(false);
              showScreen(value.substring(_screen.length));
              ref.read(selectionProvider.notifier).clear();
            } else {
              for (final screen in layout.screens) {
                if (screen.root.all.any((node) => node.id == value)) {
                  showScreen(screen.id);
                }
              }
              ref.read(selectionProvider.notifier).press(value);
            }
          },
        ),
      ],
    );
  }
}
