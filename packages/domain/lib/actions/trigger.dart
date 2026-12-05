import 'package:openlauncher_domain/actions/step.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// An event on a node that runs a list of steps.
enum Trigger {
  press('On press'),
  hold('On hold'),
  focus('On focus'),
  blur('On blur'),

  reveal('On show'),
  hide('On hide');

  const Trigger(this.label);

  final String label;
}

/// An empty list disables the prefab's default.
typedef Triggers = Map<Trigger, List<Step>>;

/// Skips what it cannot read.
Triggers triggersFromJson(Object? json) => {
  if (json is Map)
    for (final trigger in Trigger.values)
      if (json[trigger.name] case final List<Object?> steps)
        trigger: _stepsFromJson(steps),
};

Map<String, Object?> triggersToJson(Triggers triggers) => {
  for (final MapEntry(key: trigger, value: steps) in triggers.entries)
    trigger.name: _stepsToJson(steps),
};

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

List<Step> _stepsFromJson(List<Object?> json) => [
  for (final step in json) ?Step.fromJson(step),
];

List<Object?> _stepsToJson(List<Step> steps) => [
  for (final step in steps) step.toJson(),
];
