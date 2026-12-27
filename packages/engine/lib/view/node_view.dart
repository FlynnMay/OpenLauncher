import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_state.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/focus/focus_view.dart';
import 'package:openlauncher_engine/view/layouts/lifted.dart';
import 'package:openlauncher_engine/view/layouts/line_layout.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';
import 'package:openlauncher_engine/view/module_views/scroll_view.dart';
import 'package:openlauncher_engine/view/module_views/style_view.dart';
import 'package:openlauncher_engine/view/module_views/triggers_view.dart';
import 'package:openlauncher_engine/view/module_views/variables_view.dart';
import 'package:openlauncher_engine/view/module_views/visual_views.dart';
import 'package:openlauncher_engine/view/style_reading.dart';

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
    required this.node,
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

  final Node node;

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
    final framed = frame == null ? drawn : frame.wrap(node, drawn);
    final id = node.id;
    final away =
        !lifted &&
        !node.isOverlay &&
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
      node: child,
      focus: focus,
      popup: popup,
      inLine: inLine,
      shrink: shrink,
    );
    if (faded) drawn = Opacity(opacity: 0.4, child: drawn);
    return wrap?.call(child, drawn) ?? drawn;
  }

  Widget _drawn(BuildContext context, WidgetRef ref, {required bool still}) {
    final full = resolved(node, ref.watch(prefabsProvider));
    final scope = scopeOf(ref.watch, full.id, full.vars, {
      ...TemplateScope.of(context),
      if (node.isInstance) 'instance': {'id': full.id, 'name': full.name},
    });
    final frame = context.dependOnInheritedWidgetOfExactType<TileFrame>();
    final showAll = frame != null && frame.showHidden;
    if (!screen &&
        !showAll &&
        full.visibleWhen != null &&
        !isTruthy(readTemplate(ref.watch, full.visibleWhen!, scope.own))) {
      return const SizedBox.shrink();
    }
    final prefabs = ref.watch(prefabsProvider);
    final faded = <String>{};
    final kept = <Node>[];
    for (final child in full.children) {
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
    final shown = full.copyWith(children: kept);
    final look = readStyle(ref.watch, full.style, scope.own);
    final box = BoxStyle.of(look);

    final visual = switch (drawVisual(full, shrink: shrink)) {
      final drawn? => TemplateScope(values: scope.own, child: drawn),
      null => null,
    };
    final children = visual != null && shown.children.isEmpty
        ? null
        : TemplateScope(
            values: scope.inner,
            child: full.mode.inLine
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

    if (placeholder != null && full.isEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(placeholder!, style: const TextStyle(color: Colors.white60)),
          content,
        ],
      );
    }
    final targeted = full.focusable && full.focusTarget != null;
    final padding = targeted ? 0.0 : paddingOf(box);
    if (padding > 0) {
      content = Padding(padding: EdgeInsets.all(padding), child: content);
    }
    content = scrolled(
      full,
      readStyle(ref.watch, full.scroll, scope.own),
      content,
      screen: screen,
    );

    if (FocusTarget.of(context) case final target?
        when target.ids.contains(full.id)) {
      content = FocusFrame(box: target.box, bare: target.bare, child: content);
    }
    if (full.focusable) {
      final bare = switch (full.focusBare) {
        final String template => readTemplate(ref.watch, template, scope.own),
        final other => other,
      };
      content = FocusView(
        node: full,
        box: box,
        bare: bare == true || bare == 'true',
        autofocus: focus?.take() ?? false,
        still: still,
        calls: TileActions(
          context,
          ref,
          full.on,
          caller: full.id,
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
