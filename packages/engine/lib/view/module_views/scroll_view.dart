import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/view/module_views/scroll_bars.dart';
import 'package:openlauncher_engine/view/module_views/style_view.dart';

class ScreenScrollController extends ScrollController {}

class ScreenScrollView extends StatefulWidget {
  const ScreenScrollView({
    super.key,
    required this.child,
    this.clipBehavior = Clip.hardEdge,
  });

  final Widget child;
  final Clip clipBehavior;

  @override
  State<ScreenScrollView> createState() => _ScreenScrollViewState();
}

class _ScreenScrollViewState extends State<ScreenScrollView> {
  final _controller = ScreenScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _controller,
    clipBehavior: widget.clipBehavior,
    child: widget.child,
  );
}

Widget scrolled(
  Node node,
  Map<String, Object?> values,
  Widget child, {
  bool screen = false,
}) {
  if (node.mode.inLine) {
    final row = node.mode == LayoutMode.row;
    if (!(row ? node.scrollsAcross : node.scrollsDown)) return child;
    return ClipRect(
      clipper: const Inflated(overhang),
      child: ScrollBars.over(
        node,
        values,
        SingleChildScrollView(
          scrollDirection: row ? Axis.horizontal : Axis.vertical,
          clipBehavior: Clip.none,
          child: child,
        ),
      ),
    );
  }
  return ScrollBars.over(
    node,
    values,
    !node.scrollsDown
        ? child
        : screen
        ? ScreenScrollView(clipBehavior: Clip.none, child: child)
        : SingleChildScrollView(clipBehavior: Clip.none, child: child),
  );
}
