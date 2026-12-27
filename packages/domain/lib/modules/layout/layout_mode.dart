enum LayoutMode {
  flow,

  grid,

  free,

  row,

  column;

  bool get inLine => this == row || this == column;
}

enum BarEdge { left, right, top, bottom }
