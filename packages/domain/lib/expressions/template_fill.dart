import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/json/json_walk.dart';

Object? fillTemplates(
  Object? json,
  Object? Function(String template) valueOf,
) => walkJson(json, onText: (text) => isTemplate(text) ? valueOf(text) : text);

Object? fillSlots(
  Object? json,
  Set<String> roots,
  Object? Function(String root) lookup,
) => fillTemplates(
  json,
  (template) => Template.parse(template).fill(roots, lookup),
);
