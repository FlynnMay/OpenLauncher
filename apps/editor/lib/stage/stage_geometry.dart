import 'package:flutter/widgets.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/stage/resize_handles.dart';
import 'package:openlauncher_editor/stage/snapping.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_engine/view/geometry.dart';
import 'package:openlauncher_engine/view/layouts/cells_layout.dart';

Placement placementIn(Node container, String id) => placementsOf(
  container,
)[container.children.indexWhere((item) => item.id == id)];

Rect rectIn(Node container, String id, CellMetrics metrics, Size size) =>
    container.mode == LayoutMode.free
    ? container.children
          .firstWhere((item) => item.id == id)
          .transform
          .rectIn(size)
    : metrics.rectOf(placementIn(container, id));

Drop dropAt(
  Node container,
  CellMetrics metrics,
  Size size,
  Offset at,
  Node item,
  double step,
) {
  if (container.mode == LayoutMode.free) {
    final rect = container.children.any((other) => other.id == item.id)
        ? item.transform.rectIn(size)
        : Offset.zero & Size(metrics.across(item.w), metrics.down(item.h));
    final topLeft = at - rect.size.center(Offset.zero);
    return Drop(
      container.id,
      rect:
          (Offset(snapTo(topLeft.dx, step), snapTo(topLeft.dy, step)) &
                  rect.size)
              .box,
      size: size.extent,
    );
  }
  if (container.mode == LayoutMode.flow) {
    final placed = placementsOf(container);
    String? before;
    for (final (index, other) in container.children.indexed) {
      if (other.id == item.id) continue;
      final rect = metrics.rectOf(placed[index]);
      if (at.dy < rect.top - metrics.gapY / 2 ||
          at.dy < rect.bottom + metrics.gapY / 2 && at.dx < rect.center.dx) {
        before = other.id;
        break;
      }
    }
    return Drop(container.id, before: before);
  }
  final w = item.w.roundToDouble().clamp(1, container.reach).toDouble();
  final h = item.h.roundToDouble().clamp(1, SizingModule.maxRows).toDouble();
  final cell = metrics.cellAt(
    at - Offset(metrics.across(w) / 2, metrics.down(h) / 2),
  );
  return Drop(
    container.id,
    x: snapTo(cell.dx, step).clamp(0, container.reach - w).toDouble(),
    y: snapTo(cell.dy, step).clamp(0, 999).toDouble(),
  );
}

Rect dockRect(Layout layout, String edge, {double? thickness}) {
  final container =
      dockedOn(layout, edge) ??
      Node.layout(id: edge).withValue(overlayModule.name, 'dock', edge);
  final Size(:width, :height) = TvScreen.size;
  final across = container.opensAcross;
  final w = across && thickness != null
      ? thickness
      : container.openWidth.clamp(0.0, width);
  final h = !across && thickness != null
      ? thickness
      : (container.openHeight ?? height).clamp(0.0, height);
  return switch (container.edge) {
    BarEdge.right => Rect.fromLTWH(width - w, (height - h) / 2, w, h),
    BarEdge.bottom => Rect.fromLTWH((width - w) / 2, height - h, w, h),
    BarEdge.top => Rect.fromLTWH((width - w) / 2, 0, w, h),
    _ => Rect.fromLTWH(0, (height - h) / 2, w, h),
  };
}

const leastSide = 8.0;

Rect resizedRect(Rect rect, ResizeHandle handle, Offset moved, double step) {
  final left = handle.dx < 0
      ? snapTo(
          rect.left + moved.dx,
          step,
        ).clamp(double.negativeInfinity, rect.right - leastSide)
      : rect.left;
  final top = handle.dy < 0
      ? snapTo(
          rect.top + moved.dy,
          step,
        ).clamp(double.negativeInfinity, rect.bottom - leastSide)
      : rect.top;
  final right = handle.dx > 0
      ? snapTo(
          rect.right + moved.dx,
          step,
        ).clamp(left + leastSide, double.infinity)
      : rect.right;
  final bottom = handle.dy > 0
      ? snapTo(
          rect.bottom + moved.dy,
          step,
        ).clamp(top + leastSide, double.infinity)
      : rect.bottom;
  return Rect.fromLTRB(left, top, right, bottom);
}

Set<ResizeHandle> resizeHandles(Node item, Placement placed, Node container) {
  if (container.mode == LayoutMode.free) return ResizeHandle.values.toSet();
  final decided =
      (container.itemW != null || container.itemH != null) && item.isInstance;
  if (decided) return const {};
  const least = 1;
  bool across(int side) =>
      side == 0 ||
      placed.w > least ||
      (side < 0 ? placed.x > 0 : placed.x + placed.w < container.reach);
  bool down(int side) =>
      side == 0 ||
      placed.h > least ||
      (side < 0 ? placed.y > 0 : placed.h < SizingModule.maxRows);
  return {
    for (final handle in ResizeHandle.values)
      if (across(handle.dx) && down(handle.dy)) handle,
  };
}

({double x, double y, double w, double h}) resizedTo(
  Node container,
  Placement placed,
  CellMetrics metrics,
  ResizeHandle handle,
  Offset moved,
  double step,
) {
  final by = metrics.cellAt(moved);
  final columns = by.dx.round(), rows = by.dy.round();
  const least = 1;
  final left = handle.dx < 0
      ? snapTo(placed.x + by.dx, step).clamp(0, placed.x + placed.w - least)
      : placed.x;
  final top = handle.dy < 0
      ? snapTo(placed.y + by.dy, step).clamp(0, placed.y + placed.h - least)
      : placed.y;
  final right = handle.dx > 0
      ? snapTo(
          placed.x + placed.w + by.dx,
          step,
        ).clamp(left + least, container.reach)
      : placed.x + placed.w;
  final bottom = handle.dy > 0
      ? snapTo(
          placed.y + placed.h + by.dy,
          step,
        ).clamp(top + least, top + SizingModule.maxRows)
      : placed.y + placed.h;
  final flows = container.mode == LayoutMode.flow;
  return (
    x: left * 1.0,
    y: top * 1.0,
    w: flows
        ? (placed.w + handle.dx * columns).clamp(1, container.reach) * 1.0
        : (right - left) * 1.0,
    h: flows
        ? (placed.h + handle.dy * rows).clamp(1, SizingModule.maxRows) * 1.0
        : (bottom - top) * 1.0,
  );
}
