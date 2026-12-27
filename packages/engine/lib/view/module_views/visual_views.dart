import 'package:flutter/widgets.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_engine/view/module_views/app_widget_view.dart';
import 'package:openlauncher_engine/view/module_views/icon_view.dart';
import 'package:openlauncher_engine/view/module_views/meter_view.dart';
import 'package:openlauncher_engine/view/module_views/picture_view.dart';
import 'package:openlauncher_engine/view/module_views/preview_view.dart';
import 'package:openlauncher_engine/view/module_views/text_view.dart';

typedef VisualDrawer = Widget Function(
  Node node,
  Map<String, Object?> values,
  bool shrink,
);

final visualDrawers = <String, VisualDrawer>{
  textModule.name: (_, values, shrink) =>
      TextVisual(values: values, shrink: shrink),
  pictureModule.name: (_, values, _) => PictureVisual(values: values),
  iconModule.name: (_, values, _) => IconVisual(values: values),
  meterModule.name: (_, values, _) => MeterVisual(values: values),
  previewModule.name: (_, values, _) => PreviewVisual(values: values),
  appWidgetModule.name: (node, _, _) => AppWidgetVisual(node: node),
};

Widget? drawVisual(Node node, {bool shrink = false}) {
  final visual = node.visual;
  if (visual == null) return null;
  final values = {...?node.values(visual.name), 'style': node.style};
  return visualDrawers[visual.name]?.call(node, values, shrink);
}
