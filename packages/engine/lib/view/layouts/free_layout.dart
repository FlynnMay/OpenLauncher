import 'dart:math';

import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/view/focus/focus_navigation.dart';
import 'package:openlauncher_engine/view/geometry.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';

class FreeLayout extends StatelessWidget {
  const FreeLayout({super.key, required this.node, required this.tile});

  final Node node;
  final Widget Function(Node child) tile;

  @override
  Widget build(BuildContext context) {
    final node = this.node;
    final frame = context.dependOnInheritedWidgetOfExactType<LayoutFrame>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : node.children.fold(
                0.0,
                (tallest, child) =>
                    max(tallest, child.transform.rectIn(Size(width, 0)).bottom),
              );
        final size = Size(width, height);
        final placed = SizedBox.fromSize(
          size: size,
          child: ContainerScope(
            containers: [...ContainerScope.of(context), node.id],
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final child in node.shown)
                  if (!child.hidden && !child.isOverlay)
                    Positioned.fromRect(
                      key: ValueKey(child.id),
                      rect: child.transform.rectIn(size),
                      child: tile(child),
                    ),
              ],
            ),
          ),
        );
        return frame == null ? placed : frame.wrap(node, placed);
      },
    );
  }
}
