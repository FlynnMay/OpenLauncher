import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';

class LineLayout extends StatelessWidget {
  const LineLayout({
    super.key,
    required this.container,
    required this.tile,
    this.inner = false,
    this.hug = false,
  });

  final Node container;

  final Widget Function(Node child, {required bool shrink}) tile;

  final bool inner;

  final bool hug;

  bool get _scrolls => container.mode == LayoutMode.row
      ? container.scrollsAcross
      : container.scrollsDown;

  Widget? _place(Node child) {
    if (child.isOverlay || child.hidden && !child.keep) return null;
    final flex = _scrolls ? null : child.flex;
    final sized = !container.fit && (flex != null || child.aspect != null);
    Widget placed = KeyedSubtree(
      key: ValueKey(child.id),
      child: tile(child, shrink: !sized),
    );
    if (child.keep) {
      placed = Visibility.maintain(visible: !child.hidden, child: placed);
    }
    if (container.fit) return placed;
    if (child.aspect case final aspect?) {
      placed = AspectRatio(aspectRatio: aspect, child: placed);
    }
    return flex == null
        ? placed
        : Flexible(
            flex: flex.round(),
            fit: hug ? FlexFit.loose : FlexFit.tight,
            child: placed,
          );
  }

  @override
  Widget build(BuildContext context) {
    final row = container.mode == LayoutMode.row;
    final flex = Flex(
      direction: row ? Axis.horizontal : Axis.vertical,
      mainAxisSize: container.fit || inner || hug || _scrolls
          ? MainAxisSize.min
          : MainAxisSize.max,
      mainAxisAlignment: inner
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      crossAxisAlignment: switch (container.align) {
        'start' => CrossAxisAlignment.start,
        'end' => CrossAxisAlignment.end,
        'center' => CrossAxisAlignment.center,
        'stretch' => CrossAxisAlignment.stretch,
        _ when row || container.fit => CrossAxisAlignment.center,
        _ => CrossAxisAlignment.stretch,
      },
      spacing: container.gap,
      children: [for (final child in container.shown) ?_place(child)],
    );
    return container.fit && !inner && !_scrolls ? FittedBox(child: flex) : flex;
  }
}
