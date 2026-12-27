import 'package:flutter/material.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';

List<Widget> styleFields({
  required Iterable<String> keys,
  required Style style,
  required void Function(String key, Object? value) onChanged,
  double corner = 10,
}) => ruleFields(
  options: stylePropsOf(keys),
  json: style,
  onChanged: onChanged,
  corner: corner,
);
