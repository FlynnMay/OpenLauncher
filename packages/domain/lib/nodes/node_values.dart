import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/address.dart';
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

  /// An uploaded file, as a picture is saved.
  static String file(String id) => '$_file$id';

  /// The id of the uploaded file [value] is, if it is one. An id is a
  /// plain file name, never a path.
  static String? fileId(Object? value) {
    if (value is! String || !value.startsWith(_file)) return null;
    final id = value.substring(_file.length);
    final plain = id.isNotEmpty && !id.contains(_separator) && id != '..';
    return plain ? id : null;
  }

  /// Picture value [key] of node [id], read as a template.
  static String borrowed(String id, String key) =>
      '{{${addressForId(id) ?? id}.$key}}';

  /// The node whose picture value [key] the template [value] reads, if it
  /// is exactly that.
  static String? borrowedFrom(Object? value, String key) {
    if (value is! String || !value.startsWith('{{')) return null;
    final roots = Template.parse(value).roots;
    if (roots.length != 1 || value != '{{${roots.single}.$key}}') return null;
    final path = NodePath.parse(roots.single);
    return path.isWholeId ? path.idOf(1) : null;
  }

  static const _file = 'host://files/';
  static final _separator = RegExp(r'[/\\]');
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
