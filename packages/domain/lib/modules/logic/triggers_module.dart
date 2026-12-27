import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

const triggersModule = ModuleType('triggers', 'Triggers');

final _parsed = Expando<Triggers>();

extension NodeTriggers on Node {
  Triggers get on => switch (values(triggersModule.name)) {
    final values? => _parsed[values] ??= triggersFromJson(values),
    null => const {},
  };

  Node triggered(Triggers on) =>
      withModule(triggersModule.name, on.isEmpty ? null : triggersToJson(on));
}
