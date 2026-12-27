import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/json/shallow_equality.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/sources/source.dart';

const sourceModule = ModuleType('source', 'Source', use: ModuleUse.generated);

@immutable
class NodeSource {
  const NodeSource(String this.name, {this.inline, this.shared})
    : assert(name != '');

  const NodeSource.inline(Map<String, Object?> this.inline)
    : name = null,
      shared = null;

  final String? name;

  final Map<String, Object?>? inline;

  final String? shared;

  bool get isAddress => name?.contains('://') ?? false;

  Source? get resolved => isAddress
      ? Source(name!, watch: true)
      : switch (shared) {
          final String shared when shared.contains(':') => Source.fromJson(
            inline,
          )?.inPack(shared.substring(0, shared.indexOf(':'))),
          _ => Source.fromJson(inline),
        };

  SourceAt? at(String id) => switch (resolved) {
    null => null,
    final source => (id: isAddress ? name! : shared ?? id, source: source),
  };

  static NodeSource? fromJson(Object? json) => switch (json) {
    final String name when name.trim().isNotEmpty => NodeSource(name.trim()),
    final Map<Object?, Object?> inline => NodeSource.inline(
      jsonStringKeyed(inline),
    ),
    _ => null,
  };

  Object? toJson() => name ?? inline;

  @override
  bool operator ==(Object other) =>
      other is NodeSource &&
      other.name == name &&
      other.shared == shared &&
      mapsEqual(other.inline, inline);

  @override
  int get hashCode => Object.hash(name, shared);
}

extension NodeSources on Node {
  NodeSource? get source => switch (values(sourceModule.name)) {
    {'from': final String name} && final values => NodeSource(
      name,
      inline: switch (values['inline']) {
        final Map<Object?, Object?> inline => jsonStringKeyed(inline),
        _ => null,
      },
      shared: switch (values['shared']) {
        final String shared => shared,
        _ => null,
      },
    ),
    {'inline': final Map<Object?, Object?> inline} => NodeSource.inline(
      jsonStringKeyed(inline),
    ),
    _ => null,
  };

  Node withSource(NodeSource? source) =>
      withModule(sourceModule.name, switch (source) {
        null => null,
        NodeSource(:final String name) => {
          'from': name,
          'inline': ?source.inline,
          'shared': ?source.shared,
        },
        NodeSource(:final inline?) => {'inline': inline},
        _ => null,
      });
}
