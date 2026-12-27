import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_state.dart';
import 'package:openlauncher_engine/areas/screens/screen_tree.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/module_views/triggers_view.dart';

Node? _subject(
  Node container,
  Map<String, Object?>? runtime,
  Iterable<Node> nodes,
) => container
    .handedWith(runtime ?? const {})
    .map(nodes.byId)
    .nonNulls
    .firstOrNull;

Node? subjectOf(WidgetRef ref, String id) {
  final container = ref.watch(
    layoutViewProvider.select((layout) => layout.value?.container(id)),
  );
  if (container == null) return null;
  return _subject(
    container,
    ref.watch(runtimeVarsProvider.select((all) => all[id])),
    ref.watch(nodeShapesProvider).value ?? const [],
  );
}

class DockHost extends ConsumerStatefulWidget {
  const DockHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DockHost> createState() => _DockHostState();
}

class _DockHostState extends ConsumerState<DockHost> {
  final _was = <String, bool>{};

  void _sync(Map<String, Map<String, Object?>> all) {
    final containers = ref.read(layoutViewProvider).value?.opening;
    if (containers == null || !mounted) return;
    final vars = ref.read(runtimeVarsProvider.notifier);
    final overlays = ref.read(overlaysProvider.notifier);
    for (final container in containers) {
      final id = container.id;
      final open = all[id]?[openVar] == true;
      if (open == (_was[id] ?? false)) continue;
      if (open) {
        final nodes = ref.read(nodeShapesProvider).value ?? const <Node>[];
        final shapes = ref.read(nodeShapesProvider).value ?? const <Node>[];
        if (_subject(container, all[id], nodes) != null &&
            offeredFor(container, ref.read, shapes).isEmpty) {
          Future.microtask(() => vars.set(id, openVar, false));
          continue;
        }
      }
      _was[id] = open;
      if (!open) {
        overlays.remove(id);
      } else {
        overlays.opened(
          id,
          OpenOverlay(
            id,
            dim: container.overlayDim,
            blur: container.overlayBlur,
            modal: container.overlayModal,
            opener: FocusManager.instance.primaryFocus,
          ),
        );
      }
      runChain(
        context,
        ref,
        container.on[open ? Trigger.reveal : Trigger.hide] ?? const [],
        id,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(runtimeVarsProvider, (_, next) => _sync(next));
    return widget.child;
  }
}
