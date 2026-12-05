import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/actions/actions.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/operations/operations.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/variables/variable.dart';

/// Action chains per trigger. A step is an entity and one of that entity's
/// actions, or an address; chains equal to [defaults] are not stored.
class TriggerSettings extends ConsumerStatefulWidget {
  const TriggerSettings({
    super.key,
    required this.set,
    required this.onChanged,
    this.defaults = const {},
    this.scope = const {},
    this.triggers = const [
      Trigger.press,
      Trigger.hold,
      Trigger.focus,
      Trigger.blur,
    ],
  });

  /// The stored chains, and its prefab's.
  final Triggers set, defaults;

  /// The variables it can read; an entity-typed one can be a target.
  final Variables scope;

  final List<Trigger> triggers;
  final void Function(Triggers set) onChanged;

  @override
  ConsumerState<TriggerSettings> createState() => _TriggerSettingsState();
}

class _TriggerSettingsState extends ConsumerState<TriggerSettings> {
  /// Triggers with a row whose entity is not chosen yet. Not saved.
  final _drafts = <Trigger>{};

  static final _variable = RegExp(r'^\{\{(\w+)\.id\}\}$');

  List<Step> _stepsOf(Trigger trigger) =>
      widget.set[trigger] ?? widget.defaults[trigger] ?? const [];

  void _change(Trigger trigger, List<Step> steps) {
    final next = {...widget.set, trigger: steps};
    if (listEquals(steps, widget.defaults[trigger] ?? const [])) {
      next.remove(trigger);
    }
    widget.onChanged(next);
  }

  /// The entity id [target] stands for, where the editor can tell.
  String? _nodeOf(String? target) {
    final name = _variable.firstMatch(target ?? '')?.group(1);
    if (name == null) return target;
    return switch (widget.scope[name]?.value) {
      final String id when !id.contains('{{') => id,
      _ => null,
    };
  }

  /// What a step can be aimed at, under headings: entity variables in scope,
  /// then every entity with an action, by pack, with the categories packs
  /// name and hold several of on their own. Saved targets are kept.
  Map<String, Map<String, String>> _targets(List<Node> nodes) {
    final acting = [
      for (final node in nodes)
        if (node.actions.isNotEmpty) node,
    ];
    final named = ref.watch(categoriesProvider);
    final packs = {
      for (final pack in ref.watch(packsProvider).value ?? const <Pack>[])
        pack.id: pack.name,
    };
    final sizes = <String, int>{};
    for (final node in acting) {
      sizes[node.category] = (sizes[node.category] ?? 0) + 1;
    }
    bool alone(Node node) =>
        !named.containsKey(node.category) || sizes[node.category] == 1;
    final groups = <String, Map<String, String>>{
      'Variables': {
        for (final MapEntry(key: name, value: variable) in widget.scope.entries)
          if (variable.type == VarType.entity)
            '{{$name.id}}': switch (nodes.byId(_nodeOf('{{$name.id}}'))) {
              final node? => '$name (${node.name})',
              _ => name,
            },
      },
    };
    void add(String heading, Iterable<Node> which) {
      if (which.isEmpty) return;
      groups[heading] = {
        ...?groups[heading],
        for (final node in which) node.id: node.name,
      };
    }

    for (final node in acting) {
      if (node.category == userCategory) {
        add('Custom', [node]);
      } else if (alone(node)) {
        final pack = node.id.contains(':')
            ? node.id.substring(0, node.id.indexOf(':'))
            : '';
        add(packs[pack] ?? (pack.isEmpty ? 'Other' : pack), [node]);
      }
    }
    for (final MapEntry(key: category, value: label) in named.entries) {
      add(label, acting.where((e) => e.category == category && !alone(e)));
    }
    groups['Launcher'] = {
      ...?groups['Launcher'],
      ..._areas(Operation.launcher),
    };
    groups['TV'] = {...?groups['TV'], ..._areas(Operation.device)};
    for (final trigger in widget.triggers) {
      for (final step in _stepsOf(trigger)) {
        final target = step.node;
        if (step.isAddress ||
            target == null ||
            groups.values.any((choices) => choices.containsKey(target))) {
          continue;
        }
        groups['Variables']![target] =
            _variable.firstMatch(target)?.group(1) ?? target;
      }
    }
    return groups;
  }

  /// The areas of addresses starting [scheme], shown as written.
  Map<String, String> _areas(String scheme) => {
    for (final area in ref.watch(operationsRegistryProvider).areas)
      if (area.startsWith(scheme)) area: area,
  };

  /// [from] aimed at [target], an entity or an area: the same action or
  /// operation where it has one, else its first. Null if it has none.
  Step? _aimed(String target, Step? from, List<Node> nodes) {
    if (target.contains('://')) {
      final there = ref.read(operationsRegistryProvider).inArea(target);
      if (there.isEmpty) return null;
      final operation =
          there.where((one) => one.address == from?.name).firstOrNull ??
          there.first;
      return Step(
        operation.address,
        args: {
          for (final MapEntry(:key, :value) in from?.args.entries ?? const [])
            if (operation.args.containsKey(key)) key: value,
        },
      );
    }
    final offered = actionsOf(_nodeOf(target), nodes);
    if (offered.isEmpty) return null;
    final name = offered.containsKey(from?.name)
        ? from!.name
        : offered.keys.first;
    return from == null || from.isAddress
        ? Step(name, node: target)
        : retargeted(from, target, name, offered[name]);
  }

  Widget _remove(String tooltip, VoidCallback onPressed) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    icon: const Icon(Icons.delete_outline, size: 18),
    onPressed: onPressed,
  );

  /// A step's two dropdowns: side by side where there is room, else the
  /// action under the entity.
  Widget _pair(Widget node, Widget action, VoidCallback onRemoved) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final remove = _remove('Remove action', onRemoved);
          return constraints.maxWidth >= 420
              ? Row(
                  children: [
                    Expanded(child: node),
                    const SizedBox(width: 6),
                    Expanded(child: action),
                    remove,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: node),
                        remove,
                      ],
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(right: 40),
                      child: action,
                    ),
                  ],
                );
        },
      );

  /// Sets one step's fields apart from the next.
  Widget _stepRow(List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 2,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );

  /// One saved step: its entity and that entity's action, or an area and the
  /// operation there; then its arguments.
  Widget _row(
    Trigger trigger,
    int index,
    List<Node> nodes,
    Map<String, Map<String, String>> targets,
  ) {
    final steps = _stepsOf(trigger);
    final step = steps[index];
    void put(Step? next) => _change(trigger, [
      for (final (i, one) in steps.indexed)
        if (i != index) one else ?next,
    ]);
    final registry = ref.watch(operationsRegistryProvider);
    final target = step.isAddress ? Operation.areaOf(step.name) : step.node;
    final actions = step.isAddress
        ? const <String, Action>{}
        : actionsOf(_nodeOf(target), nodes);
    // What the second box offers, and what the chosen one is told.
    final offered = step.isAddress
        ? {for (final one in registry.inArea(target!)) one.address: one.label}
        : {
            for (final MapEntry(key: name, value: action) in actions.entries)
              name: action.label.isEmpty ? name : action.label,
          };
    final args = step.isAddress
        ? registry[step.name]?.args
        : actions[step.name]?.args;
    final theme = Theme.of(context);
    return _stepRow([
      _pair(
        SearchBox(
          value: target,
          groups: targets,
          hint: 'Entity',
          onChanged: (next) {
            if (_aimed(next, step, nodes) case final aimed?) put(aimed);
          },
        ),
        ChoiceBox<String>(
          value: step.name,
          hint: 'Action',
          choices: {
            // Keeps a saved one that is not there.
            if (args == null) step.name: step.name,
            ...offered,
          },
          onChanged: (name) => put(
            step.isAddress
                ? Step(
                    name,
                    args: {
                      for (final MapEntry(:key, :value) in step.args.entries)
                        if (registry[name]?.args.containsKey(key) ?? false)
                          key: value,
                    },
                  )
                : retargeted(step, target ?? '', name, actions[name]),
          ),
        ),
        () => put(null),
      ),
      if (args == null)
        Text(
          step.isAddress
              ? 'There is nothing at "${step.name}".'
              : 'This entity has no action "${step.name}".',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        )
      else if (args.isNotEmpty) ...[
        const SizedBox(height: 8),
        ...optionFields(
          options: argFields(args),
          values: {
            for (final MapEntry(:key, :value) in step.args.entries) key: value,
          },
          onChanged: (told) => put(
            Step(step.name, node: step.isAddress ? null : target, args: told),
          ),
        ),
      ],
    ]);
  }

  /// A new step with no entity yet; choosing one saves it with that entity's
  /// first action.
  Widget _draft(
    Trigger trigger,
    List<Node> nodes,
    Map<String, Map<String, String>> targets,
  ) => _stepRow([
    _pair(
      SearchBox(
        value: null,
        groups: targets,
        hint: 'Entity',
        onChanged: (target) {
          final aimed = _aimed(target, null, nodes);
          if (aimed == null) return;
          setState(() => _drafts.remove(trigger));
          _change(trigger, [..._stepsOf(trigger), aimed]);
        },
      ),
      const ChoiceBox<String>(
        value: null,
        hint: 'Action',
        choices: {},
        onChanged: null,
      ),
      () => setState(() => _drafts.remove(trigger)),
    ),
  ]);

  List<Widget> _trigger(
    Trigger trigger,
    List<Node> nodes,
    Map<String, Map<String, String>> targets,
  ) {
    final theme = Theme.of(context);
    final steps = _stepsOf(trigger);
    final inherits = widget.defaults[trigger]?.isNotEmpty ?? false;
    final own = widget.set.containsKey(trigger);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(trigger.label, style: theme.textTheme.labelLarge),
            ),
            if (inherits && !own)
              Text('From prefab', style: theme.textTheme.bodySmall),
            if (inherits && own)
              IconButton(
                tooltip: 'Reset to prefab',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.restart_alt, size: 18),
                onPressed: () =>
                    widget.onChanged({...widget.set}..remove(trigger)),
              ),
            _remove('Remove trigger', () {
              setState(() => _drafts.remove(trigger));
              _change(trigger, const []);
            }),
          ],
        ),
      ),
      if (steps.isEmpty && inherits)
        Text('Prefab actions disabled', style: theme.textTheme.bodySmall),
      for (final index in Iterable<int>.generate(steps.length))
        _row(trigger, index, nodes, targets),
      if (_drafts.contains(trigger)) _draft(trigger, nodes, targets),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _drafts.contains(trigger)
              ? null
              : () => setState(() => _drafts.add(trigger)),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add action'),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final targets = _targets(nodes);
    final shown = [
      for (final trigger in widget.triggers)
        if (_stepsOf(trigger).isNotEmpty ||
            widget.set.containsKey(trigger) ||
            _drafts.contains(trigger))
          trigger,
    ];
    final addable = [
      for (final trigger in widget.triggers)
        if (!shown.contains(trigger)) trigger,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shown.isEmpty)
          Text('No triggers', style: Theme.of(context).textTheme.bodySmall),
        for (final trigger in shown) ..._trigger(trigger, nodes, targets),
        if (shown.isNotEmpty && addable.isNotEmpty) const Divider(height: 16),
        if (addable.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<Trigger>(
              tooltip: 'Add trigger',
              onSelected: (trigger) => setState(() => _drafts.add(trigger)),
              itemBuilder: (context) => [
                for (final trigger in addable)
                  PopupMenuItem(value: trigger, child: Text(trigger.label)),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [Icon(Icons.add, size: 18), Text('Add trigger')],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
