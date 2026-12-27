import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openlauncher_engine/view/focus/navigation.dart';

class ContainerScope extends InheritedWidget {
  const ContainerScope({
    super.key,
    required this.containers,
    required super.child,
  });

  final List<String> containers;

  static List<String> of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ContainerScope>()
          ?.containers ??
      const [];

  static List<String> peek(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ContainerScope>()?.containers ??
      const [];

  @override
  bool updateShouldNotify(ContainerScope oldWidget) =>
      !listEquals(containers, oldWidget.containers);
}

class FocusBounds extends InheritedWidget {
  const FocusBounds({super.key, required this.visible, required super.child});

  final Rect? Function() visible;

  @override
  bool updateShouldNotify(FocusBounds oldWidget) => false;
}

Rect focusRect(FocusNode node) {
  final rect = node.rect;
  final bounds = node.context
      ?.getInheritedWidgetOfExactType<FocusBounds>()
      ?.visible();
  if (bounds == null) return rect;
  return Rect.fromLTRB(
    rect.left.clamp(bounds.left, bounds.right),
    rect.top.clamp(bounds.top, bounds.bottom),
    rect.right.clamp(bounds.left, bounds.right),
    rect.bottom.clamp(bounds.top, bounds.bottom),
  );
}

class TileTraversal extends StatelessWidget {
  const TileTraversal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FocusTraversalGroup(policy: _ContainerPolicy(), child: child);
}

class _ContainerPolicy extends ReadingOrderTraversalPolicy {
  _ContainerPolicy() : super(requestFocusCallback: _focusOnly);

  static void _focusOnly(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) => node.requestFocus();

  static NavSpot<FocusNode> _spot(FocusNode node) =>
      NavSpot(node, focusRect(node), switch (node.context) {
        null => const [],
        final context => ContainerScope.peek(context),
      });

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final scope = currentNode.nearestScope;
    if (scope == null || currentNode == scope) {
      return super.inDirection(currentNode, direction);
    }
    final target = navigate(
      _spot(currentNode),
      [
        for (final node in scope.traversalDescendants)
          if (node != currentNode && node.canRequestFocus) _spot(node),
      ],
      switch (direction) {
        TraversalDirection.left => NavDirection.left,
        TraversalDirection.right => NavDirection.right,
        TraversalDirection.up => NavDirection.up,
        TraversalDirection.down => NavDirection.down,
      },
    );
    if (target == null) return false;
    target.id.requestFocus();
    return true;
  }
}
