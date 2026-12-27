import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_engine/view/focus/focus_tile.dart';
import 'package:openlauncher_engine/view/module_views/style_view.dart';

class FirstFocus {
  bool _taken = false;

  bool take() => !_taken && (_taken = true);
}

class TileFocus extends InheritedWidget {
  const TileFocus({super.key, required this.focused, required super.child});

  final bool focused;

  static bool? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TileFocus>()?.focused;

  @override
  bool updateShouldNotify(TileFocus oldWidget) => focused != oldWidget.focused;
}

class FocusTarget extends InheritedWidget {
  const FocusTarget({
    super.key,
    required this.ids,
    required this.box,
    required this.bare,
    required super.child,
  });

  final Set<String> ids;

  final BoxStyle box;

  final bool bare;

  static FocusTarget? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FocusTarget>();

  @override
  bool updateShouldNotify(FocusTarget oldWidget) =>
      !setEquals(ids, oldWidget.ids) ||
      box != oldWidget.box ||
      bare != oldWidget.bare;
}

class FocusFrame extends StatelessWidget {
  const FocusFrame({
    super.key,
    required this.box,
    required this.child,
    this.bare = false,
    this.corner = 10,
  });

  final BoxStyle box;
  final Widget child;
  final bool bare;

  final double corner;

  @override
  Widget build(BuildContext context) {
    final focused = TileFocus.of(context) ?? false;
    final fill = styleFill(box);
    final outline = box.border;
    final shape = styleShape(box, corner);
    return AnimatedContainer(
      duration: FocusTile.duration,
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: BoxDecoration(
        borderRadius: shape,
        border: Border.all(
          color: focused
              ? Colors.white
              : outline == null
              ? Colors.transparent
              : Color(outline),
          width: outline == null ? 2 : box.borderWidth,
        ),
      ),
      decoration: BoxDecoration(
        gradient: fill.gradient,
        color: fill.gradient != null
            ? null
            : fill.color ??
                  (!bare
                      ? Theme.of(context).colorScheme.surfaceContainerHigh
                      : focused
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.transparent),
        borderRadius: shape,
        boxShadow: styleShadow(box),
      ),
      child: child,
    );
  }
}

typedef RemoteCalls = ({
  VoidCallback press,
  void Function(bool held)? hold,
  void Function(bool focused)? focus,
});

class FocusView extends StatelessWidget {
  const FocusView({
    super.key,
    required this.node,
    required this.box,
    required this.bare,
    required this.calls,
    required this.child,
    this.corner = 10,
    this.autofocus = false,
    this.still = false,
  });

  final Node node;
  final BoxStyle box;

  final bool bare;

  final RemoteCalls calls;
  final Widget child;

  final double corner;

  final bool autofocus;

  final bool still;

  @override
  Widget build(BuildContext context) {
    final target = node.focusTarget;
    return FocusTile(
      autofocus: autofocus,
      still: still,
      focusedScale: node.focusScale,
      onSelect: calls.press,
      onMenu: calls.hold,
      onFocus: calls.focus,
      builder: (context, focused) => TileFocus(
        focused: focused,
        child: target != null
            ? FocusTarget(
                ids: {target, '${node.id}/$target'},
                box: box,
                bare: bare,
                child: child,
              )
            : FocusFrame(box: box, bare: bare, corner: corner, child: child),
      ),
    );
  }
}
