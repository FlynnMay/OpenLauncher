import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

bool _written(Object? value) => value is String && value.contains('{{');

Style readStyle(Watch watch, Style style, Map<String, Object?> scope) =>
    !style.values.any(_written)
    ? style
    : {
        for (final MapEntry(:key, :value) in style.entries)
          key: _written(value)
              ? readTemplate(watch, value as String, scope)
              : value,
      };
