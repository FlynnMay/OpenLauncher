import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/overlays/overlays.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher/core/values/values.dart';
import 'package:openlauncher/core/variables/variables.dart';
import 'package:openlauncher/features/modules/focus_drawer.dart';
import 'package:openlauncher/features/modules/layout_drawer.dart';
import 'package:openlauncher/features/modules/lifted.dart';
import 'package:openlauncher/features/modules/line_layout.dart';
import 'package:openlauncher/features/modules/scroll_drawer.dart';
import 'package:openlauncher/features/modules/style_drawer.dart';
import 'package:openlauncher/features/modules/triggers_drawer.dart';
import 'package:openlauncher/features/modules/variables_drawer.dart';
import 'package:openlauncher/features/modules/visual_drawers.dart';

class TileFrame extends InheritedWidget {
  const TileFrame({
    super.key,
    required this.wrap,
    this.still = false,
    this.showHidden = true,
    required super.child,
  });

  final Widget Function(Node node, Widget tile) wrap;

  final bool still;

  final bool showHidden;

  @override
  bool updateShouldNotify(TileFrame oldWidget) =>
      wrap != oldWidget.wrap ||
      still != oldWidget.still ||
      showHidden != oldWidget.showHidden;
}

class NodeView extends ConsumerWidget {
  const NodeView({
    super.key,
    required this.component,
    this.focus,
    this.popup,
    this.inLine = false,
    this.shrink = false,
    this.screen = false,
    this.tall = false,
    this.placeholder,
    this.wrap,
    this.lifted = false,
  });

  final Node component;

  final FirstFocus? focus;

  final String? popup;

  final bool inLine;

  final bool shrink;

  final bool screen;

  final bool tall;

  final String? placeholder;

  final Widget Function(Node child, Widget drawn)? wrap;

  final bool lifted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frame = screen
        ? null
        : context.dependOnInheritedWidgetOfExactType<TileFrame>();
    final drawn = _drawn(context, ref, still: frame?.still ?? false);
    final framed = frame == null ? drawn : frame.wrap(component, drawn);
    final id = component.id;
    final away =
        !lifted &&
        !component.isOverlay &&
        ref.watch(
          overlaysProvider.select((all) => all.any((open) => open.id == id)),
        );
    return away ? LiftedSpot(id: id, child: framed) : framed;
  }

  Widget _child(
    Node child, {
    bool inLine = false,
    bool shrink = false,
    bool faded = false,
  }) {
    Widget drawn = NodeView(
      component: child,
      focus: focus,
      popup: popup,
      inLine: inLine,
      shrink: shrink,
    );
    if (faded) drawn = Opacity(opacity: 0.4, child: drawn);
    return wrap?.call(child, drawn) ?? drawn;
  }

  Widget _drawn(BuildContext context, WidgetRef ref, {required bool still}) {
    final node = resolved(component, ref.watch(prefabsProvider));
    final scope = scopeOf(ref.watch, node.id, node.vars, {
      ...TemplateScope.of(context),
      if (component.isInstance) 'instance': {'id': node.id, 'name': node.name},
    });
    final frame = context.dependOnInheritedWidgetOfExactType<TileFrame>();
    final showAll = frame != null && frame.showHidden;
    if (!screen &&
        !showAll &&
        node.visibleWhen != null &&
        !isTruthy(readTemplate(ref.watch, node.visibleWhen!, scope.own))) {
      return const SizedBox.shrink();
    }
    final prefabs = ref.watch(prefabsProvider);
    final faded = <String>{};
    final kept = <Node>[];
    for (final child in node.children) {
      final seen = resolved(child, prefabs);
      final out =
          seen.hidden || !isShown(ref.watch, child, prefabs, scope.inner);
      if (showAll && out) {
        faded.add(child.id);
        kept.add(child.withVisible(true));
      } else if (!out) {
        kept.add(child);
      } else if (seen.keep) {
        kept.add(child.withVisible(false).withKeep(true));
      }
    }
    final shown = node.copyWith(children: kept);
    final look = readStyle(ref.watch, node.style, scope.own);
    final box = BoxStyle.of(look);

    final visual = switch (drawVisual(node, shrink: shrink)) {
      final drawn? => TemplateScope(values: scope.own, child: drawn),
      null => null,
    };
    final children = visual != null && shown.children.isEmpty
        ? null
        : TemplateScope(
            values: scope.inner,
            child: node.mode.inLine
                ? LineLayout(
                    container: shown,
                    inner: inLine,
                    hug: tall,
                    tile: (child, {required shrink}) => _child(
                      child,
                      inLine: true,
                      shrink: shrink,
                      faded: faded.contains(child.id),
                    ),
                  )
                : ChildrenLayout(
                    container: shown,
                    tile: (child) =>
                        _child(child, faded: faded.contains(child.id)),
                  ),
          );
    Widget content = switch ((visual, children)) {
      (final visual?, final children?) => Stack(
        fit: StackFit.expand,
        children: [visual, children],
      ),
      _ => visual ?? children!,
    };

    if (placeholder != null && node.isEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(placeholder!, style: const TextStyle(color: Colors.white60)),
          content,
        ],
      );
    }
    final targeted = node.focusable && node.focusTarget != null;
    final padding = targeted ? 0.0 : paddingOf(box);
    if (padding > 0) {
      content = Padding(padding: EdgeInsets.all(padding), child: content);
    }
    content = scrolled(
      node,
      readStyle(ref.watch, node.scroll, scope.own),
      content,
      screen: screen,
    );

    if (FocusTarget.of(context) case final target?
        when target.ids.contains(node.id)) {
      content = FocusFrame(box: target.box, bare: target.bare, child: content);
    }
    if (node.focusable) {
      final bare = switch (node.focusBare) {
        final String template => readTemplate(ref.watch, template, scope.own),
        final other => other,
      };
      content = FocusView(
        node: node,
        box: box,
        bare: bare == true || bare == 'true',
        autofocus: focus?.take() ?? false,
        still: still,
        calls: TileActions(
          context,
          ref,
          node.on,
          component: node.id,
          scope: scope.own,
          popup: popup,
        ).remote,
        child: content,
      );
    } else {
      content = NodeBox(box: box, child: content);
    }
    return StyleScope.under(context, look, styleOpacity(box, content));
  }
}
