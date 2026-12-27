import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_engine/areas/overlays/docked_node.dart';
import 'package:openlauncher_engine/view/focus/focus_navigation.dart';
import 'package:openlauncher_engine/view/layouts/cells_layout.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';
import 'package:openlauncher_engine/view/node_view.dart';

class PrefabScreen extends ConsumerWidget {
  const PrefabScreen({super.key});

  static const _margin = 60.0;

  static const _mostScale = 3.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final container = ref.watch(editedLayoutProvider)?.start.root;
    final root = container?.children.firstOrNull;
    if (container == null || root == null) {
      return SizedBox.fromSize(size: TvScreen.size);
    }
    if (root.isDocked) {
      return SizedBox.fromSize(
        size: TvScreen.size,
        child: Material(
          color: const Color(0xFF14151A),
          child: TileTraversal(
            child: DockHold(
              ids: {root.id},
              child: DockedNode(container: root),
            ),
          ),
        ),
      );
    }
    final width =
        container.columns * prefabCellWidth +
        (container.columns - 1) * container.spacingX;
    final metrics = CellMetrics(container, width);
    final w = metrics.across(root.w), h = metrics.down(root.h);
    final Size(width: across, height: down) = TvScreen.size;
    final scale = min(
      _mostScale,
      min((across - 2 * _margin) / w, (down - 2 * _margin) / h),
    );
    return SizedBox.fromSize(
      size: TvScreen.size,
      child: Material(
        color: const Color(0xFF14151A),
        child: TileTraversal(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: (across - w * scale) / 2,
                top: (down - h * scale) / 2,
                width: width,
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.topLeft,
                  child: ChildrenLayout(
                    container: container,
                    tile: (component) => NodeView(component: component),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
