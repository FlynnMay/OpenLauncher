import 'package:openlauncher_domain/actions/action.dart';
import 'package:openlauncher_domain/modules/logic/actions_module.dart';
import 'package:openlauncher_domain/modules/logic/source_module.dart';
import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_access.dart';
import 'package:openlauncher_domain/variables/variable.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// The key of the variable holding the device's own name.
const deviceNameKey = 'name';

/// The category of a node the user made, unless it says another.
const userCategory = 'value';

/// The keys of a node's picture in its data, and the shapes it can take.
abstract final class NodePicture {
  /// A file path or SVG markup.
  static const icon = 'icon';

  static const shape = 'shape';

  /// Values of [shape]: full frame artwork, or line art with no frame.
  /// Anything else is a padded icon.
  static const banner = 'banner', lineArt = 'line';
}

/// What a node that stands for a thing holds. Its static values are public
/// variables, the device's own name apart.
extension NodeData on Node {
  /// Its static values, without the device name.
  Map<String, Object?> get data => {
    for (final MapEntry(:key, :value) in vars.entries)
      if (key != deviceNameKey) key: value.value,
  };

  /// The device's own name for it, else its label.
  String get deviceName => switch (vars[deviceNameKey]?.value) {
    final String name when name.isNotEmpty => name,
    _ => name,
  };

  /// With [more] merged over its static values.
  Node withData(Map<String, Object?> more) => withVars({
    ...vars,
    for (final MapEntry(:key, :value) in more.entries)
      key: Variable(value, access: NodeAccess.public),
  });

  /// With its own name as the device's name, unless it has one.
  Node withDeviceName() =>
      vars.containsKey(deviceNameKey) ? this : withData({deviceNameKey: name});

  /// With [label] as its name.
  Node withLabel(String label) => copyWith(name: label);

  /// What `{{self...}}` reads for an action of it.
  Map<String, Object?> get self => {
    'id': id,
    'label': name,
    'name': deviceName,
    'category': category,
    ...data,
  };
}

extension NodesById on Iterable<Node> {
  Node? byId(String? id) => where((node) => node.id == id).firstOrNull;
}

/// Whether [a] and [b] are the same nodes, in the same order.
bool sameNodes(List<Node> a, List<Node> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i].toJson()].toString() ==
        [for (var i = 0; i < b.length; i++) b[i].toJson()].toString();

/// A node from entity JSON; null unless it has an id.
Node? nodeFromEntityJson(Object? json) {
  if (json case {'id': final String id} when id.isNotEmpty) {
    final label = _nonEmpty(json['label']) ?? id;
    final data = <String, Object?>{
      if (json['data'] case final Map<Object?, Object?> data)
        for (final MapEntry(:key, :value) in data.entries)
          if (key is String) key: value,
    };
    return Node(
          id: id,
          name: label,
          category: _nonEmpty(json['category']) ?? userCategory,
          inbox: json['placed'] == true,
        )
        .withData({
          ...data,
          deviceNameKey:
              data[deviceNameKey] ?? _nonEmpty(json['name']) ?? label,
        })
        .withSource(NodeSource.fromJson(json['source']))
        .withActions({
          if (json['actions'] case final Map<Object?, Object?> actions)
            for (final MapEntry(:key, :value) in actions.entries)
              if (key is String && key.isNotEmpty) key: ?Action.fromJson(value),
        });
  }
  return null;
}

/// The entity JSON of [node].
Map<String, Object?> entityJsonOf(Node node) => {
  'id': node.id,
  'category': node.category,
  'label': node.name,
  if (node.deviceName != node.name) 'name': node.deviceName,
  if (node.data case final data when data.isNotEmpty) 'data': data,
  'source': ?node.source?.toJson(),
  if (node.actions case final actions when actions.isNotEmpty)
    'actions': {
      for (final MapEntry(key: name, value: action) in actions.entries)
        name: action.toJson(),
    },
  if (node.inbox) 'placed': true,
};

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

String? _nonEmpty(Object? value) =>
    value is String && value.isNotEmpty ? value : null;
