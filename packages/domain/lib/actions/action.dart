import 'package:meta/meta.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/json/shallow_equality.dart';
import 'package:openlauncher_domain/nodes/node_access.dart';
import 'package:openlauncher_domain/sources/source.dart';

/// What a node offers to be told to do: the operation it runs, what it gives
/// it, and the steps that follow. Saved as `{"do", "with", "then", ...}`.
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

  /// The operation's address; saved as `do`.
  final String operation;

  /// Saved as `with`. A template reads the node as `self`.
  final Map<String, Object?> bound;

  /// Arguments a step may add, each with its allowed values; empty is any.
  final Map<String, List<String>> args;

  /// Display name; empty for the name it goes by.
  final String label;

  /// Default icon for a button that does this.
  final String icon;

  /// Done next, in order, once this has succeeded.
  final List<Step> then;

  /// Who can tell it to run.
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

/// Where an entity's live values come from: one source, written as an
/// address (`launcher://clock`), the name of a source in the same pack
/// (`states`), or in place (`{url: ..., every: 60}`).
@immutable
class Feed {
  const Feed(String this.name, {this.inline, this.shared}) : assert(name != '');

  const Feed.inline(Map<String, Object?> this.inline)
    : name = null,
      shared = null;

  /// An address, or a pack source's name.
  final String? name;

  /// A source written in place, kept as written so a half typed one is not
  /// lost; or the pack source [name] names, once found.
  final Map<String, Object?>? inline;

  /// What a pack source's fetch is known by, once found: `<pack>:<name>`.
  final String? shared;

  bool get isAddress => name?.contains('://') ?? false;

  /// The source, if it can be read: an address, or one written in place.
  Source? get source => isAddress
      ? Source(name!, watch: true)
      : switch (shared) {
          final String shared when shared.contains(':') => Source.fromJson(
            inline,
          )?.inPack(shared.substring(0, shared.indexOf(':'))),
          _ => Source.fromJson(inline),
        };

  /// The source and what its fetch is known by, for an entity called [id].
  SourceAt? at(String id) => switch (source) {
    null => null,
    final source => (id: isAddress ? name! : shared ?? id, source: source),
  };

  static Feed? fromJson(Object? json) => switch (json) {
    final String name when name.trim().isNotEmpty => Feed(name.trim()),
    final Map<Object?, Object?> inline => Feed.inline(jsonStringKeyed(inline)),
    _ => null,
  };

  Object? toJson() => name ?? inline;

  @override
  bool operator ==(Object other) =>
      other is Feed &&
      other.name == name &&
      other.shared == shared &&
      mapsEqual(other.inline, inline);

  @override
  int get hashCode => Object.hash(name, shared);
}
