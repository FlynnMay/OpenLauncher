import 'package:meta/meta.dart';
import 'package:openlauncher_domain/expressions/expression.dart';

export 'package:openlauncher_domain/expressions/expression.dart'
    show isTruthy, numberOf, valueText;

@immutable
class Template {
  const Template._(this._parts);

  static final _parsed = <String, Template>{};

  factory Template.parse(String source) {
    final kept = _parsed[source];
    if (kept != null) return kept;
    if (_parsed.length > 2048) _parsed.clear();
    return _parsed[source] = Template._parseNew(source);
  }

  factory Template._parseNew(String source) {
    final parts = <Object>[];
    var end = 0;
    for (final match in _slot.allMatches(source)) {
      if (match.start > end) parts.add(source.substring(end, match.start));
      parts.add(Expression.parse(match[1]!));
      end = match.end;
    }
    if (end < source.length) parts.add(source.substring(end));
    return Template._(parts);
  }

  static final _slot = RegExp(r'\{\{(.*?)\}\}');

  final List<Object> _parts;

  String? get problem => _parts
      .whereType<Expression>()
      .map((expr) => expr.problem)
      .nonNulls
      .firstOrNull;

  Set<String> get roots => {
    for (final part in _parts)
      if (part is Expression) ...part.roots,
  };

  Object? evaluate(Object? Function(String root) lookup) => switch (_parts) {
    [final Expression only] => only.value(lookup),
    _ => render(lookup),
  };

  String render(Object? Function(String root) lookup) => [
    for (final part in _parts)
      part is Expression ? valueText(part.value(lookup)) : part,
  ].join();

  static String renameRoots(
    String source,
    String Function(String root) rename,
  ) => source.replaceAllMapped(
    _slot,
    (slot) => '{{${Expression.parse(slot[1]!).withRootsRenamed(rename)}}}',
  );

  static String withoutSlots(String source) => source.replaceAll(_slot, '');

  Object? fill(Set<String> roots, Object? Function(String root) lookup) {
    bool known(Expression expr) => roots.containsAll(expr.roots);
    if (_parts case [final Expression only] when known(only)) {
      return only.value(lookup);
    }
    return [
      for (final part in _parts)
        switch (part) {
          final Expression expr when known(expr) => valueText(
            expr.value(lookup),
          ),
          final Expression expr => '{{${expr.source}}}',
          _ => part,
        },
    ].join();
  }
}

bool isTemplate(String text) => text.contains('{{');

Map<String, Object?> valuePaths(String root, Object? value) => switch (value) {
  final Map<Object?, Object?> parts => {
    for (final MapEntry(:key, value: part) in parts.entries)
      ...valuePaths('$root.$key', part),
  },
  final List<Object?> several => {
    for (final (index, part) in several.indexed)
      ...valuePaths('$root[$index]', part),
  },
  _ => {root: value},
};
