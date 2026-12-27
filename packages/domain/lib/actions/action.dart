import 'package:meta/meta.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/json/shallow_equality.dart';
import 'package:openlauncher_domain/nodes/node_access.dart';

@immutable
class Action {
  const Action({
    required this.operation,
    this.bound = const {},
    this.args = const {},
    this.label = '',
    this.icon = '',
    this.then = const [],
    this.access = NodeAccess.public,
  });

  final String operation;

  final Map<String, Object?> bound;

  final Map<String, List<String>> args;

  final String label;

  final String icon;

  final List<Step> then;

  final NodeAccess access;

  static Action? fromJson(Object? json) => switch (json) {
    {'do': final String operation} => Action(
      operation: operation,
      bound: jsonStringKeyed(json['with']),
      args: _choicesFrom(json['args']),
      label: switch (json['label']) {
        final String label => label,
        _ => '',
      },
      icon: switch (json['icon']) {
        final String icon => icon,
        _ => '',
      },
      access: NodeAccess.named(json['access'], NodeAccess.public),
      then: [
        if (json['then'] case final List<Object?> steps)
          for (final step in steps) ?Step.fromJson(step),
      ],
    ),
    _ => null,
  };

  static Map<String, List<String>> _choicesFrom(Object? json) => {
    for (final MapEntry(:key, :value) in jsonStringKeyed(json).entries)
      key: _asStrings(value),
  };

  static List<String> _asStrings(Object? value) => [
    if (value is List)
      for (final choice in value) '$choice',
  ];

  Map<String, Object?> toJson() => {
    'do': operation,
    if (bound.isNotEmpty) 'with': bound,
    if (args.isNotEmpty) 'args': args,
    if (label.isNotEmpty) 'label': label,
    if (icon.isNotEmpty) 'icon': icon,
    if (access != NodeAccess.public) 'access': access.name,
    if (then.isNotEmpty) 'then': [for (final step in then) step.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is Action &&
      other.operation == operation &&
      other.label == label &&
      other.icon == icon &&
      other.access == access &&
      listsEqual(other.then, then) &&
      mapsEqual(other.bound, bound) &&
      other.args.length == args.length &&
      args.entries.every((arg) => listsEqual(other.args[arg.key], arg.value));

  @override
  int get hashCode => Object.hash(operation, label, icon);
}
