import 'package:openlauncher_domain/entities/entities.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/variables/variable.dart';

/// A node that stands for a thing, as an app, an input or a value does: its
/// static [data] are public variables, and [name] is the device's own name.
Node thing({
  required String id,
  required String category,
  required String label,
  String? name,
  Map<String, Object?> data = const {},
  Feed? feed,
  Map<String, EntityAction> actions = const {},
  bool inbox = false,
}) => Node(id: id, name: label, category: category, inbox: inbox)
    .withVars({
      deviceNameKey: Variable(name ?? label, access: NodeAccess.public),
      for (final MapEntry(:key, :value) in data.entries)
        key: Variable(value, access: NodeAccess.public),
    })
    .withFeed(feed)
    .withActions(actions);
