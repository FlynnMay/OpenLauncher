import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';

/// One thing to do: [node]'s action called [name], or the operation at [name]
/// when it is an address. Saved as `{"do", "node", "with"}`.
@immutable
class Step {
  const Step(this.name, {this.node, this.args = const {}});

  /// An action's name, or an address; saved as `do`.
  final String name;

  /// The node whose action it runs, or that an operation is about.
  final String? node;

  /// Saved as `with`.
  final Map<String, Object?> args;

  bool get isAddress => name.contains('://');

  String? arg(String key) => switch (args[key]) {
    final String value => value,
    _ => null,
  };

  static Step? fromJson(Object? json) => switch (json) {
    {'do': final String name} when name.isNotEmpty => Step(
      name,
      node: switch (json['node']) {
        final String node when node.isNotEmpty => node,
        _ => null,
      },
      args: jsonStringKeyed(json['with']),
    ),
    _ => null,
  };

  Map<String, Object?> toJson() => {
    'do': name,
    'node': ?node,
    if (args.isNotEmpty) 'with': args,
  };

  @override
  bool operator ==(Object other) =>
      other is Step &&
      other.name == name &&
      other.node == node &&
      const MapEquality<String, Object?>().equals(other.args, args);

  @override
  int get hashCode =>
      Object.hash(name, node, Object.hashAllUnordered(args.keys));
}
