import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';

export 'package:openlauncher_domain/modules/layout/layout_mode.dart';
export 'package:openlauncher_domain/save/screens.dart';

export 'layout_cards.dart';
export 'placement.dart';
export 'screen.dart';
export 'tree_ids.dart';
export 'tree_repair.dart';

extension NodeTree on Node {
  Iterable<Node> get containers sync* {
    if (!isInstance) yield this;
    for (final child in children) {
      yield* child.containers;
    }
  }

  Iterable<Node> get cellContainers sync* {
    if (!isInstance) yield this;
    for (final child in children) {
      if (!child.isOverlay) yield* child.cellContainers;
    }
  }

  Iterable<Node> get contents => containers
      .expand((container) => container.children)
      .where((child) => !child.isContainer && !child.isOverlay);

  Iterable<Node> get ownContents => cellContainers
      .expand((container) => container.children)
      .where((child) => !child.isContainer && !child.isOverlay);

  bool get isEmpty =>
      children.every((child) => child.isContainer && child.isEmpty);

  Node rebuild(
    List<Node> Function(Node container, List<Node> children) change,
  ) {
    if (isInstance && children.isNotEmpty) {
      return copyWith(
        children: [for (final holder in children) holder.rebuild(change)],
      );
    }
    return isInstance
        ? this
        : copyWith(
            children: change(this, [
              for (final child in children) child.rebuild(change),
            ]),
          );
  }

  bool get _fitted => mode.inLine && fit;

  bool get scrollsAcross =>
      wantsAcross &&
      mode != LayoutMode.column &&
      mode != LayoutMode.free &&
      !_fitted;

  bool get scrollsDown =>
      wantsDown &&
      mode != LayoutMode.row &&
      mode != LayoutMode.free &&
      !_fitted;

  String? get scrollbar => scrollsAcross || scrollsDown ? wantsBar : null;

  int get reach => scrollsAcross ? LayoutModule.maxReach : columns;

  bool get decides => itemW != null || itemH != null || prefabRules.isNotEmpty;

  List<Node> get shown {
    if (!decides) return children;
    final rules = prefabRules;
    return [
      for (final child in children)
        if (child.isInstance)
          switch (child.underRule(rules[child.prefab])) {
            final ruled => ruled.sized(
              itemW ?? ruled.w,
              itemH ?? ruled.h,
              x: ruled.x,
              y: ruled.y,
            ),
          }
        else
          child,
    ];
  }
}
