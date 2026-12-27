import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/view/focus/focus_navigation.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';

@immutable
class CellMetrics {
  CellMetrics(Node container, double width)
    : this._(container, width, columnsOf(container));

  CellMetrics.shown(Node container, double width)
    : this._(container, width, container.columns);

  CellMetrics._(Node container, double width, int columns)
    : gapX = container.spacingX,
      gapY = container.spacingY,
      cellWidth = (width - (columns - 1) * container.spacingX) / columns,
      _rowHeight = container.rowHeight;

  static const cellRatio = 1.45;

  final double gapX, gapY, cellWidth;
  final double? _rowHeight;

  double get cellHeight => _rowHeight ?? cellWidth / cellRatio;

  double across(double cells) => cells * cellWidth + (cells - 1) * gapX;

  double down(double cells) => cells * cellHeight + (cells - 1) * gapY;

  Rect rectOf(Placement placement) => Rect.fromLTWH(
    placement.x * (cellWidth + gapX),
    placement.y * (cellHeight + gapY),
    across(placement.w),
    down(placement.h),
  );

  Offset cellAt(Offset point) =>
      Offset(point.dx / (cellWidth + gapX), point.dy / (cellHeight + gapY));
}

class CellsLayout extends StatelessWidget {
  const CellsLayout({super.key, required this.container, required this.tile});

  final Node container;
  final Widget Function(Node child) tile;

  @override
  Widget build(BuildContext context) {
    final container = this.container;
    final shown = container.shown;
    final frame = context.dependOnInheritedWidgetOfExactType<LayoutFrame>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = CellMetrics.shown(container, constraints.maxWidth);
        final placements = placementsOf(container);
        final rows = rowCount(placements);
        final across = container.scrollsAcross;
        final cells = SizedBox(
          width: across
              ? metrics.across(columnsOf(container, placements) * 1.0)
              : null,
          height: rows == 0 ? 0 : metrics.down(rows),
          child: ContainerScope(
            containers: [...ContainerScope.of(context), container.id],
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (index, child) in shown.indexed)
                  if (!child.hidden && !child.isOverlay)
                    Positioned.fromRect(
                      key: ValueKey(child.id),
                      rect: metrics.rectOf(placements[index]),
                      child: tile(child),
                    ),
              ],
            ),
          ),
        );
        final framed = frame == null ? cells : frame.wrap(container, cells);
        return across
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: framed,
              )
            : framed;
      },
    );
  }
}
