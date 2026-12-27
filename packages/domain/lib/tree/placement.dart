import 'dart:math';

import 'package:meta/meta.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/tree/tree.dart';

@immutable
class Placement {
  const Placement(this.x, this.y, this.w, this.h);

  final double x, y, w, h;

  @override
  bool operator ==(Object other) =>
      other is Placement &&
      other.x == x &&
      other.y == y &&
      other.w == w &&
      other.h == h;

  @override
  int get hashCode => Object.hash(x, y, w, h);

  @override
  String toString() => 'Placement($x, $y, ${w}x$h)';
}

List<Placement> placeItems(List<Node> items, int columns, LayoutMode mode) {
  if (items.any((item) => item.isOverlay)) {
    return _placedAmongOverlays(items, columns, mode);
  }
  if (mode == LayoutMode.free) {
    return [for (final _ in items) _noCells];
  }
  final cells = _TakenCells(columns);
  final placed = List<Placement?>.filled(items.length, null);
  if (mode == LayoutMode.grid) _placeWhereAsked(items, cells, placed);
  _placeInOrder(items, cells, placed, flow: mode != LayoutMode.grid);
  return placed.cast();
}

const _noCells = Placement(0, 0, 0, 0);

List<Placement> _placedAmongOverlays(
  List<Node> items,
  int columns,
  LayoutMode mode,
) {
  final rest = placeItems(
    [
      for (final item in items)
        if (!item.isOverlay) item,
    ],
    columns,
    mode,
  ).iterator;
  return [
    for (final item in items)
      item.isOverlay ? _noCells : (rest..moveNext()).current,
  ];
}

void _placeWhereAsked(
  List<Node> items,
  _TakenCells cells,
  List<Placement?> placed,
) {
  for (final (index, item) in items.indexed) {
    final x = item.x?.round(), y = item.y?.round();
    final w = min(item.w.round(), cells.columns), h = item.h.round();
    if (x != null && y != null && cells.isFree(x, y, w, h)) {
      placed[index] = cells.take(x, y, w, h);
    }
  }
}

void _placeInOrder(
  List<Node> items,
  _TakenCells cells,
  List<Placement?> placed, {
  required bool flow,
}) {
  var cursorX = 0, cursorY = 0;
  for (final (index, item) in items.indexed) {
    if (placed[index] != null) continue;
    final w = min(item.w.round(), cells.columns), h = item.h.round();
    var x = flow ? cursorX : 0;
    var y = flow ? cursorY : 0;
    while (!cells.isFree(x, y, w, h)) {
      x++;
      if (x + w > cells.columns) {
        x = 0;
        y++;
      }
    }
    placed[index] = cells.take(x, y, w, h);
    cursorX = x;
    cursorY = y;
  }
}

class _TakenCells {
  _TakenCells(this.columns);

  final int columns;
  final _taken = <(int, int)>{};

  bool isFree(int x, int y, int w, int h) =>
      x + w <= columns && !_covered(x, y, w, h).any(_taken.contains);

  Placement take(int x, int y, int w, int h) {
    _taken.addAll(_covered(x, y, w, h));
    return Placement(x * 1.0, y * 1.0, w * 1.0, h * 1.0);
  }

  Iterable<(int, int)> _covered(int x, int y, int w, int h) => w <= 0 || h <= 0
      ? const []
      : Iterable.generate(w * h, (cell) => (x + cell % w, y + cell ~/ w));
}

List<Placement> placementsOf(Node container) =>
    placeItems(container.shown, container.reach, container.mode);

int columnsOf(Node container, [List<Placement>? placements]) =>
    !container.scrollsAcross
    ? container.columns
    : (placements ?? placementsOf(container)).fold(
        container.columns,
        (columns, p) => max(columns, (p.x + p.w).ceil()),
      );

double rowCount(Iterable<Placement> placements) =>
    placements.fold(0, (rows, p) => max(rows, p.y + p.h));

Node? overlayForm(Node item, Map<String, Prefab> prefabs) {
  if (!item.isInstance) return null;
  final container = resolved(item, prefabs);
  return container.isOverlay ? container : null;
}

Layout withOverlayInstances(Layout layout, Map<String, Prefab> prefabs) =>
    layout.rebuild(
      (_, items) => [
        for (final item in items) overlayForm(item, prefabs) ?? item,
      ],
    );
