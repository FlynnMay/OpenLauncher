import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/variables/variable.dart';

Node thing({
  required String id,
  required String category,
  required String label,
  String? name,
  Map<String, Object?> data = const {},
  NodeSource? fetch,
  Map<String, Action> actions = const {},
  bool inbox = false,
}) => Node(id: id, name: label, category: category, inbox: inbox)
    .withVars({
      deviceNameKey: Variable(name ?? label, access: NodeAccess.public),
      for (final MapEntry(:key, :value) in data.entries)
        key: Variable(value, access: NodeAccess.public),
    })
    .withSource(fetch)
    .withActions(actions);

Overrides packOverrides(Map<String, Map<String, Object?>> values) => Overrides({
  for (final MapEntry(key: pack, value: given) in values.entries)
    pack: {
      'modules': {
        'variables': {
          for (final MapEntry(:key, :value) in given.entries)
            key: {'value': value},
        },
      },
    },
});
