import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_layer.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/focus/focus_navigation.dart';
import 'package:openlauncher_engine/view/focus/focus_tile.dart';
import 'package:openlauncher_engine/view/focus/focus_view.dart';
import 'package:openlauncher_engine/view/module_views/triggers_view.dart';
import 'package:openlauncher_engine/view/node_view.dart';

class DockHold extends InheritedWidget {
  const DockHold({super.key, required this.ids, required super.child});

  final Set<String> ids;

  @override
  bool updateShouldNotify(DockHold oldWidget) =>
      !ids.containsAll(oldWidget.ids) || !oldWidget.ids.containsAll(ids);
}

class DockedNode extends ConsumerStatefulWidget {
  const DockedNode({super.key, required this.container});

  final Node container;

  @override
  ConsumerState<DockedNode> createState() => _DockedNodeState();
}

class _DockedNodeState extends ConsumerState<DockedNode>
    with SingleTickerProviderStateMixin {
  static const _revealMs = 150;

  static const _tallest = 0.8;

  final _box = GlobalKey(), _contents = GlobalKey();

  late final _opened = AnimationController(vsync: this);
  bool _held = false;

  bool? _open;

  FirstFocus? _first;

  Node get _container => widget.container;

  Object? get _opening => _container.valueOf(overlayModule, 'opening');
  Object? get _reveal => _container.valueOf(overlayModule, 'reveal');

  int get _barMs => switch (_opening) {
    'slide' || 'fade' => 200,
    'instant' => 0,
    _ => FocusTile.duration.inMilliseconds,
  };

  int get _totalMs => switch (_reveal) {
    'late' => _barMs + _revealMs,
    'fade' || 'slide' => max(_barMs, _revealMs),
    _ => _barMs,
  };

  double get _barOpen {
    final at = _opened.value * _totalMs;
    if (_barMs == 0) return at > 0 || _opened.value == 1 ? 1 : 0;
    return Curves.easeOut.transform((at / _barMs).clamp(0, 1));
  }

  double get _revealed => switch (_reveal) {
    'late' => ((_opened.value * _totalMs - _barMs) / _revealMs).clamp(0, 1),
    'fade' || 'slide' => Curves.easeOut.transform(_opened.value),
    _ => 1,
  };

  void _sync(bool open) {
    if (open == _open) return;
    _open = open;
    _first = open ? FirstFocus() : null;
    if (_totalMs == 0) {
      _opened.value = open ? 1 : 0;
      return;
    }
    _opened.duration = Duration(milliseconds: _totalMs);
    open ? _opened.forward() : _opened.reverse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _held =
        context.dependOnInheritedWidgetOfExactType<DockHold>()?.ids.contains(
          _container.id,
        ) ??
        false;
  }

  @override
  void dispose() {
    _opened.dispose();
    super.dispose();
  }

  Rect? _visible() => switch ((_box.currentContext ?? _contents.currentContext)
      ?.findRenderObject()) {
    final RenderBox box when box.attached && box.hasSize =>
      box.localToGlobal(Offset.zero) & box.size,
    _ => null,
  };

  Widget _appearing(Widget tile, Alignment edge) => _reveal == 'always'
      ? tile
      : AnimatedBuilder(
          animation: _opened,
          child: tile,
          builder: (context, tile) {
            final shown = _revealed;
            return Opacity(
              opacity: shown,
              child: _reveal == 'slide'
                  ? Transform.translate(
                      offset: Offset(edge.x, edge.y) * (28 * (1 - shown)),
                      child: tile,
                    )
                  : tile,
            );
          },
        );

  Node _offered() => subjectOf(ref, _container.id) == null
      ? _container
      : offeredIn(
          _container,
          ref.watch,
          ref.watch(nodeShapesProvider).value ?? const [],
        );

  Widget _contentsOf(Node shown, Alignment from, {bool shrink = false}) {
    final container = _container;
    final popup = container.closeOnPress ? container.id : null;
    final box = NodeView(
      component: shown,
      screen: true,
      tall: shrink,
      focus: _first,
      popup: popup,
      placeholder: 'Nothing here yet. Add things from the web page.',
      wrap: (_, drawn) => _appearing(drawn, from),
    );
    return FocusBounds(
      key: _contents,
      visible: _visible,
      child: container.edge == BarEdge.right && container.closed != null
          ? Directionality(textDirection: TextDirection.rtl, child: box)
          : box,
    );
  }

  Widget _watched(Widget child) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (inside) {
      if (!mounted) return;
      runChain(
        context,
        ref,
        _container.on[inside ? Trigger.focus : Trigger.blur] ?? const [],
        _container.id,
      );
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final container = _container;
    final shown = _offered();
    final open =
        _held ||
        ref.watch(
          runtimeVarsProvider.select(
            (all) => all[container.id]?[openVar] == true,
          ),
        );
    _sync(open);
    if (container.isEmpty && !open) return const SizedBox.shrink();
    final edge = container.edge;
    final alignment = switch (edge) {
      BarEdge.left => Alignment.centerLeft,
      BarEdge.right => Alignment.centerRight,
      BarEdge.top => Alignment.topCenter,
      BarEdge.bottom => Alignment.bottomCenter,
      null => Alignment.center,
    };
    return LayoutBuilder(
      builder: (context, screen) {
        final width = container.openWidth.clamp(0.0, screen.maxWidth);
        final tall = container.openHeight?.clamp(0.0, screen.maxHeight);
        if (edge == null) {
          return AnimatedBuilder(
            animation: _opened,
            child: _contentsOf(shown, alignment, shrink: tall == null),
            builder: (context, contents) {
              final open = _barOpen;
              if (open == 0) return const SizedBox.shrink();
              return Align(
                child: Opacity(
                  opacity: _opening == 'fade' ? open : 1,
                  child: _watched(
                    ConstrainedBox(
                      key: _box,
                      constraints: BoxConstraints(
                        minWidth: width,
                        maxWidth: width,
                        minHeight: tall ?? 0,
                        maxHeight: tall ?? screen.maxHeight * _tallest,
                      ),
                      child: contents,
                    ),
                  ),
                ),
              );
            },
          );
        }
        final height = tall ?? screen.maxHeight;
        final across = container.opensAcross;
        final full = across ? width : height;
        final closed = (container.closed ?? 0).clamp(0.0, full);
        return Align(
          alignment: alignment,
          child: _watched(
            AnimatedBuilder(
              animation: _opened,
              child: _contentsOf(shown, alignment),
              builder: (context, contents) {
                final open = _barOpen;
                if (container.hiddenWhenClosed && open == 0) {
                  return const SizedBox.shrink();
                }
                final fading = _opening == 'fade';
                final shown = fading
                    ? (open > 0 ? full : closed)
                    : closed + (full - closed) * open;
                final scrim = Colors.black.withValues(alpha: 0.94 * open);
                final strip = full == 0 ? 0.0 : closed / full;
                return Container(
                  key: _box,
                  width: across ? shown : width,
                  height: across ? height : shown,
                  clipBehavior: Clip.hardEdge,
                  decoration: BoxDecoration(
                    gradient: container.box.isEmpty
                        ? LinearGradient(
                            begin: alignment,
                            end: -alignment,
                            colors: [scrim, scrim, scrim.withValues(alpha: 0)],
                            stops: const [0, 0.8, 1],
                          )
                        : null,
                  ),
                  child: _Faded(
                    amount: fading && open > 0 ? open : 1,
                    from: alignment,
                    kept: strip,
                    child: OverflowBox(
                      alignment: _opening == 'slide' ? -alignment : alignment,
                      minWidth: width,
                      maxWidth: width,
                      minHeight: height,
                      maxHeight: height,
                      child: contents,
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _Faded extends StatelessWidget {
  const _Faded({
    required this.amount,
    required this.from,
    required this.kept,
    required this.child,
  });

  final double amount, kept;
  final Alignment from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (amount >= 1) return child;
    final rest = Colors.white.withValues(alpha: amount);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: from,
        end: -from,
        colors: [Colors.white, Colors.white, rest, rest],
        stops: [0, kept, kept, 1],
      ).createShader(bounds),
      child: child,
    );
  }
}
