import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/after_frame.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/dragging.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/stage/anchor_marks.dart';
import 'package:openlauncher_editor/stage/layer_stack.dart';
import 'package:openlauncher_editor/stage/prefab_screen.dart';
import 'package:openlauncher_editor/stage/resize_handles.dart';
import 'package:openlauncher_editor/stage/show_hidden.dart';
import 'package:openlauncher_editor/stage/snapping.dart';
import 'package:openlauncher_editor/stage/stage_geometry.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_engine/areas/overlays/docked_node.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/view/focus/focus_navigation.dart';
import 'package:openlauncher_engine/view/geometry.dart';
import 'package:openlauncher_engine/view/layouts/cells_layout.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';
import 'package:openlauncher_engine/view/node_view.dart';
import 'package:openlauncher_engine/view/widgets/node_thumbnail.dart';

class Stage extends ConsumerStatefulWidget {
  const Stage({super.key, required this.editing});

  final bool editing;

  static Size? sizeOf(String id) =>
      _StageState._box(_StageState._current?._grids[id])?.size;

  @override
  ConsumerState<Stage> createState() => _StageState();
}

class _StageState extends ConsumerState<Stage> {
  static _StageState? _current;

  @override
  void initState() {
    super.initState();
    _current = this;
  }

  @override
  void dispose() {
    if (_current == this) _current = null;
    super.dispose();
  }

  final _screen = GlobalKey();

  final _grids = <String, GlobalKey>{}, _boxes = <String, GlobalKey>{};

  var _parents = const <String, Node>{};

  Rect? _marker;

  String? _over;

  static RenderBox? _box(GlobalKey? key) =>
      switch (key?.currentContext?.findRenderObject()) {
        final RenderBox box when box.attached && box.hasSize => box,
        _ => null,
      };

  Widget _grid(Node container, Widget grid) => KeyedSubtree(
    key: _grids.putIfAbsent(
      container.slotHolder ?? container.id,
      GlobalKey.new,
    ),
    child: widget.editing && container.mode == LayoutMode.free
        ? Consumer(
            builder: (context, ref, child) => ref.watch(snapProvider)
                ? SnapGrid(step: ref.watch(snapStepProvider), child: child!)
                : child!,
            child: grid,
          )
        : grid,
  );

  Widget _plainTile(Node item, Widget tile) => tile;

  Widget _editTile(Node item, Widget tile) {
    final parent = _parents[item.id];
    if (parent == null) return tile;
    final fixed = item.id == ref.read(editedPrefabProvider)?.root.id;
    Widget handle(String label, Widget picture, Widget child) => fixed
        ? child
        : DragHandle(
            data: Dragged(
              item: item,
              placed: true,
              label: label,
              picture: picture,
            ),
            child: child,
          );
    Widget boxed(Widget child) => item.isContainer || parent.mode.inLine
        ? KeyedSubtree(
            key: _boxes.putIfAbsent(item.id, GlobalKey.new),
            child: child,
          )
        : child;
    final still = _Selectable(
      id: item.id,
      child: AbsorbPointer(child: tile),
    );
    if (item.isContainer) {
      return boxed(
        handle(
          item.name.isNotEmpty
              ? item.name
              : item.has(layoutModule.name)
              ? 'Layout'
              : 'Empty',
          const SymbolArt(Icons.dashboard_outlined),
          _Selectable(
            id: item.id,
            shape: shapeOf(item),
            resting: Colors.white24,
            child: tile,
          ),
        ),
      );
    }
    if (!item.isInstance) {
      return boxed(
        handle(
          item.visual?.label ?? 'Node',
          const SymbolArt(Icons.widgets_outlined),
          still,
        ),
      );
    }
    final source = item.handed.firstOrNull ?? '';
    final node = ref.read(nodesProvider).value?.byId(source);
    return boxed(
      node != null
          ? handle(node.name, NodeThumbnail(node: node, padding: 4), still)
          : handle(
              source.isEmpty ? 'Prefab' : source,
              NodeArt(node: source),
              still,
            ),
    );
  }

  ({Drop? drop, String? dockTo, Rect marker})? _target(
    Offset pointer,
    Dragged dragged,
  ) {
    final layout = ref.read(editedLayoutProvider);
    if (layout == null) return null;
    if (dragged.docking) {
      final screen = _box(_screen);
      if (screen == null) return null;
      final at = screen.globalToLocal(pointer);
      final edge = edgeNear(
        at.dx,
        at.dy,
        screen.size.width,
        screen.size.height,
        freeEdges(layout),
      );
      if (edge == null) return null;
      return (drop: null, dockTo: edge, marker: dockRect(layout, edge));
    }
    final item = dragged.item;
    var container = layout.start.root;
    String? dockTo;
    for (final dock in layout.docked) {
      final into = dock.isInstance ? dock.children.firstOrNull : dock;
      final grid = _grids[into?.id];
      if (into == null || _box(grid) == null) continue;
      final showing = grid?.currentContext
          ?.getInheritedWidgetOfExactType<FocusBounds>()
          ?.visible();
      if (showing?.contains(pointer) ?? false) {
        container = into;
        dockTo = dock.id;
      }
    }
    if (dockTo != _over) setState(() => _over = dockTo);
    for (Node? inner = container; inner != null;) {
      container = inner;
      inner = null;
      for (final other in container.children) {
        final box = other.isContainer ? _box(_boxes[other.id]) : null;
        if (other.id != item.id &&
            box != null &&
            (Offset.zero & box.size).contains(box.globalToLocal(pointer))) {
          inner = other;
        }
      }
    }
    if (whyNot(ref, dragged, container.id) != null) return null;
    final screen = _box(_screen);
    if (screen == null) return null;
    if (container.mode.inLine) return _inLine(container, pointer, item, screen);
    final grid = _box(_grids[container.id]);
    if (grid == null) return null;

    final metrics = CellMetrics(container, grid.size.width);
    final drop = dropAt(
      container,
      metrics,
      grid.size,
      grid.globalToLocal(pointer),
      item,
      stepIn(
        container,
        snap: ref.read(snapProvider),
        step: ref.read(snapStepProvider),
      ),
    );

    final after = findContainer(
      dropItem(layout, item, drop, opens: dragged.opens),
      container.id,
    )!.container;
    final rect = rectIn(after, item.id, metrics, grid.size);
    return (
      drop: drop,
      dockTo: null,
      marker: MatrixUtils.transformRect(grid.getTransformTo(screen), rect),
    );
  }

  ({Drop? drop, String? dockTo, Rect marker})? _inLine(
    Node container,
    Offset pointer,
    Node item,
    RenderBox screen,
  ) {
    final box = _box(_boxes[container.id]);
    if (box == null) return null;
    Rect on(RenderBox box) => MatrixUtils.transformRect(
      box.getTransformTo(screen),
      Offset.zero & box.size,
    );
    final row = container.mode == LayoutMode.row;
    final at = screen.globalToLocal(pointer);
    final whole = on(box);
    const thick = 4.0;
    String? before;
    var along = row ? whole.left : whole.top;
    for (final child in container.children) {
      final rect = switch (child.id == item.id
          ? null
          : _box(_boxes[child.id])) {
        null => null,
        final box => on(box),
      };
      if (rect == null) continue;
      if (row ? at.dx < rect.center.dx : at.dy < rect.center.dy) {
        before = child.id;
        along = ((row ? rect.left : rect.top) + along) / 2;
        break;
      }
      along = row ? rect.right : rect.bottom;
    }
    return (
      drop: Drop(container.id, before: before),
      dockTo: null,
      marker: row
          ? Rect.fromLTWH(along - thick / 2, whole.top, thick, whole.height)
          : Rect.fromLTWH(whole.left, along - thick / 2, whole.width, thick),
    );
  }

  ({
    Found found,
    Placement placed,
    CellMetrics metrics,
    Rect rect,
    Size size,
    Rect parent,
  })?
  _picked() {
    final layout = ref.read(editedLayoutProvider);
    final ids = ref.read(selectionProvider);
    if (layout == null || ids.length != 1) return null;
    final found = findItems(layout, ids).singleOrNull;
    final grid = _box(_grids[found?.parent.id]), screen = _box(_screen);
    if (found == null || grid == null || screen == null) return null;
    final container = found.parent;
    final placed = placementIn(container, found.item.id);
    final metrics = CellMetrics(container, grid.size.width);
    return (
      found: found,
      placed: placed,
      metrics: metrics,
      size: grid.size,
      rect: MatrixUtils.transformRect(
        grid.getTransformTo(screen),
        rectIn(container, found.item.id, metrics, grid.size),
      ),
      parent: MatrixUtils.transformRect(
        grid.getTransformTo(screen),
        Offset.zero & grid.size,
      ),
    );
  }

  Layout? _resized;

  void Function(Handle node)? _resizing;

  void _resize(ResizeHandle handle, Offset moved) {
    final picked = _picked();
    final layout = ref.read(editedLayoutProvider);
    if (picked == null || layout == null) return;
    final (:found, :placed, :metrics, :size, rect: _, parent: _) = picked;
    final container = found.parent;
    final grid = _box(_grids[container.id]), screen = _box(_screen);
    if (grid == null || screen == null) return;
    final by = moved / grid.getTransformTo(screen).getMaxScaleOnAxis();
    final step = stepIn(
      container,
      snap: ref.read(snapProvider),
      step: ref.read(snapStepProvider),
    );
    final void Function(Handle node) resize;
    if (container.mode == LayoutMode.free) {
      final box = resizedRect(
        found.item.transform.rectIn(size),
        handle,
        by,
        step,
      ).box;
      resize = (node) => node.place(box, size.extent);
    } else {
      final to = resizedTo(container, placed, metrics, handle, by, step);
      resize = (node) => node.module(sizingModule.name)
        ..set('w', to.w)
        ..set('h', to.h)
        ..set('x', to.x)
        ..set('y', to.y);
    }
    final preview = Document(
      layout: layout,
      prefabs: ref.read(prefabsProvider),
    );
    resize(preview.node(found.item.id));
    final next = preview.layout;
    final after = findItems(next, {found.item.id}).single;
    setState(() {
      _resized = next;
      _resizing = resize;
      _marker = MatrixUtils.transformRect(
        grid.getTransformTo(screen),
        rectIn(after.parent, after.item.id, metrics, size),
      );
    });
  }

  void _resizeDone({required bool kept}) {
    final resize = _resizing;
    final id = _picked()?.found.item.id;
    setState(() {
      _resized = null;
      _resizing = null;
      _marker = null;
    });
    if (kept && resize != null && id != null) {
      editNodes(context, ref, [id], resize);
    }
  }

  void _mark(Rect? marker) {
    if (marker != _marker) setState(() => _marker = marker);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final layout = ref.watch(editedLayoutProvider);
    final prefab = ref.watch(editedPrefabProvider) != null;
    _parents = {
      for (final container in layout?.all ?? const <Node>[])
        for (final child in container.children) child.id: container,
    };
    final screen = LayoutFrame(
      wrap: _grid,
      child: TileFrame(
        wrap: editing ? _editTile : _plainTile,
        still: editing,
        showHidden: ref.watch(showHiddenProvider),
        child: DragTarget<Dragged>(
          onWillAcceptWithDetails: (_) => editing,
          onMove: (details) =>
              _mark(_target(details.offset, details.data)?.marker),
          onLeave: (_) {
            _mark(null);
            if (_over != null) setState(() => _over = null);
          },
          onAcceptWithDetails: (details) {
            final target = _target(details.offset, details.data);
            _mark(null);
            if (_over != null) setState(() => _over = null);
            if (target?.dockTo case final dockTo?) {
              dockPrefab(context, ref, dockTo, details.data.docks!);
            } else if (target?.drop case final drop?) {
              placeDragged(context, ref, details.data, drop);
            }
          },
          builder: (context, held, _) => Stack(
            key: _screen,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: editing
                    ? ref.read(selectionProvider.notifier).clear
                    : null,
                child: prefab ? const PrefabScreen() : const TvScreen(),
              ),
              if (editing && !prefab)
                Positioned.fill(
                  child: LayerStack(navigator: TvScreen.navigator),
                ),
              if (editing)
                Positioned.fill(
                  child: AfterFrame(
                    read: _picked,
                    same: (a, b) =>
                        a?.rect == b?.rect &&
                        a?.parent == b?.parent &&
                        a?.found.item.transform == b?.found.item.transform &&
                        a?.found.item.id == b?.found.item.id &&
                        a?.found.parent.mode == b?.found.parent.mode,
                    builder: (context, picked) => Stack(
                      children: [
                        if (picked != null &&
                            picked.found.parent.mode == LayoutMode.free &&
                            !picked.found.item.isOverlay)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: AnchorMarks(
                                  parent: picked.parent,
                                  transform: picked.found.item.transform,
                                ),
                              ),
                            ),
                          ),
                        if (picked != null)
                          ResizeHandles(
                            rect: _resized == null
                                ? picked.rect
                                : _marker ?? picked.rect,
                            handles: resizeHandles(
                              picked.found.item,
                              picked.placed,
                              picked.found.parent,
                            ),
                            onDragged: _resize,
                            onDone: _resizeDone,
                          ),
                      ],
                    ),
                  ),
                ),
              if (layout != null &&
                  !prefab &&
                  held.any((dragged) => dragged?.docking ?? false))
                for (final id in freeEdges(layout))
                  Positioned.fromRect(
                    rect: dockRect(layout, id, thickness: 8),
                    child: const IgnorePointer(
                      child: ColoredBox(color: Color(0x9940C4FF)),
                    ),
                  ),
              if (_marker case final marker?)
                Positioned.fromRect(
                  rect: marker,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.lightBlueAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.lightBlueAccent,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return DockHold(
      ids: {
        if (editing && !ref.watch(barReplayProvider)) ...{
          ?_over,
          for (final one in ref.watch(selectedProvider)) ...[
            if (one.item.isOverlay) one.item.id,
            ?one.overlay?.id,
          ],
        },
      },
      child: screen,
    );
  }
}

class _Selectable extends ConsumerWidget {
  const _Selectable({
    required this.id,
    required this.child,
    this.shape = const BorderRadius.all(Radius.circular(10)),
    this.resting,
  });

  final String id;
  final Widget child;
  final BorderRadius shape;

  final Color? resting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(
      selectionProvider.select((ids) => ids.contains(id)),
    );
    final outline = selected ? Colors.lightBlueAccent : resting;
    return GestureDetector(
      onTap: () => ref.read(selectionProvider.notifier).press(id),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: outline == null
              ? null
              : Border.all(color: outline, width: selected ? 2 : 1),
        ),
        child: child,
      ),
    );
  }
}
