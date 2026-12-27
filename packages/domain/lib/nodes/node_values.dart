import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/address.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_access.dart';
import 'package:openlauncher_domain/variables/variable.dart';

const deviceNameKey = 'name';

const userCategory = 'value';

abstract final class NodePicture {
  static const icon = 'icon';

  static const shape = 'shape';

  static const banner = 'banner', lineArt = 'line';

  static String file(String id) => '$_file$id';

  static String? fileId(Object? value) {
    if (value is! String || !value.startsWith(_file)) return null;
    final id = value.substring(_file.length);
    final plain = id.isNotEmpty && !id.contains(_separator) && id != '..';
    return plain ? id : null;
  }

  static bool isInPack(Object? value) =>
      value is String &&
      value.startsWith(inPack) &&
      value.contains('/images/', inPack.length);

  static const inPack = 'pack:';

  static String borrowed(String id, String key) =>
      '{{${addressForId(id) ?? id}.$key}}';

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

extension NodeData on Node {
  Map<String, Object?> get data => {
    for (final MapEntry(:key, :value) in vars.entries)
      if (key != deviceNameKey) key: value.value,
  };

  String get deviceName => switch (vars[deviceNameKey]?.value) {
    final String name when name.isNotEmpty => name,
    _ => name,
  };

  Node withData(Map<String, Object?> more) => withVars({
    ...vars,
    for (final MapEntry(:key, :value) in more.entries)
      key: Variable(value, access: NodeAccess.public),
  });

  Node withDeviceName() =>
      vars.containsKey(deviceNameKey) ? this : withData({deviceNameKey: name});

  Node withLabel(String label) => copyWith(name: label);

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

bool sameNodes(List<Node> a, List<Node> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i].toJson()].toString() ==
        [for (var i = 0; i < b.length; i++) b[i].toJson()].toString();
