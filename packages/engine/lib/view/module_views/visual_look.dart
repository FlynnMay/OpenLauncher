import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/module_views/style_view.dart';
import 'package:openlauncher_engine/view/module_views/variables_view.dart';
import 'package:openlauncher_engine/view/style_reading.dart';

Color cssColour(Object? css, [Color otherwise = Colors.white]) =>
    switch (BoxStyle.parseColor(css)) {
      null => otherwise,
      final argb => Color(argb),
    };

Style visualStyle(
  BuildContext context,
  WidgetRef ref,
  Map<String, Object?> values,
) => readStyle(ref.watch, {
  ...StyleScope.of(context),
  ...styleFromJson(values['style']),
}, TemplateScope.of(context));

String visualText(BuildContext context, WidgetRef ref, Object? template) {
  if (template is! String) return template == null ? '' : '$template';
  return valueText(
    readTemplate(ref.watch, template, TemplateScope.of(context)),
  );
}
