import 'dart:ui';

import 'package:openlauncher_domain/nodes/nodes.dart';

extension BoxRect on Box {
  Rect get rect => Rect.fromLTRB(left, top, right, bottom);
}

extension ExtentSize on Extent {
  Size get size => Size(width, height);
}

extension RectBox on Rect {
  Box get box => Box.fromLTRB(left, top, right, bottom);
}

extension SizeExtent on Size {
  Extent get extent => Extent(width, height);
}

extension NodeTransformRect on NodeTransform {
  Rect rectIn(Size size) => boxIn(size.extent).rect;

  NodeTransform covering(Rect rect, Size size) =>
      coveringBox(rect.box, size.extent);
}

NodeTransform transformAt(Rect rect) => NodeTransform.atBox(rect.box);
