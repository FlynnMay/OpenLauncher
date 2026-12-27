import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/layouts/cells_layout.dart';
import 'package:openlauncher_engine/view/layouts/free_layout.dart';
import 'package:openlauncher_engine/view/module_views/style_view.dart';
import 'package:openlauncher_engine/view/module_views/variables_view.dart';

class LayoutFrame extends InheritedWidget {
  const LayoutFrame({super.key, required this.wrap, required super.child});

  final Widget Function(Node container, Widget grid) wrap;

  @override
  bool updateShouldNotify(LayoutFrame oldWidget) => wrap != oldWidget.wrap;
}

class ChildrenLayout extends StatelessWidget {
  const ChildrenLayout({
    super.key,
    required this.container,
    required this.tile,
  });

  final Node container;
  final Widget Function(Node child) tile;

  @override
  Widget build(BuildContext context) {
    final container = this.container;
    final grid = container.mode == LayoutMode.free
        ? FreeLayout(node: container, tile: tile)
        : CellsLayout(container: container, tile: tile);
    final scoped = container.vars.isEmpty
        ? grid
        : Consumer(
            builder: (context, ref, child) => TemplateScope(
              values: scopeOf(
                ref.watch,
                container.id,
                container.vars,
                TemplateScope.of(context),
              ).inner,
              child: child!,
            ),
            child: grid,
          );
    return StyleScope.under(context, container.style, scoped);
  }
}

BorderRadius shapeOf(Node node) => styleShape(node.box, defaultCorner);
