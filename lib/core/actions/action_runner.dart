import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/operations/operations.dart';
import 'package:openlauncher/core/services/services.dart';
import 'package:openlauncher/core/sources/pack_values.dart';
import 'package:openlauncher/core/variables/scope.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/expressions/template_fill.dart';
import 'package:openlauncher_domain/modules/modules.dart';

class ImproperStep extends FormatException {
  const ImproperStep(super.message);
}

/// Throws [ImproperStep] if there is none.
({Node node, Action action}) targetOf(Step step, Iterable<Node> nodes) {
  final id = step.node;
  if (id == null || id.isEmpty) {
    throw ImproperStep('"${step.name}" names no node');
  }
  final node = nodes.where((one) => one.id == id).firstOrNull;
  if (node == null) throw ImproperStep('There is no node "$id"');
  final action = node.actions[step.name];
  if (action == null) {
    throw ImproperStep('${node.name} has no "${step.name}"');
  }
  return (node: node, action: action);
}

/// An address is checked as it runs.
bool isProper(Step step, Iterable<Node> nodes) {
  if (step.isAddress) return true;
  try {
    targetOf(step, nodes);
    return true;
  } on ImproperStep {
    return false;
  }
}

/// Every entity's, first of each name, when [target] is known only as it runs.
Map<String, Action> actionsOf(String? target, Iterable<Node> nodes) {
  if (nodes.byId(target) case final node?) return node.actions;
  final everyAction = nodes.expand((node) => node.actions.entries);
  final firstOfEach = <String, Action>{};
  for (final MapEntry(key: name, value: action) in everyAction) {
    firstOfEach.putIfAbsent(name, () => action);
  }
  return firstOfEach;
}

/// Keeps only the arguments [action] lets a step add.
Step retargeted(Step step, String target, String name, Action? action) => Step(
  name,
  node: target,
  args: {
    for (final MapEntry(:key, :value) in step.args.entries)
      if (action?.args.containsKey(key) ?? false) key: value,
  },
);

final actionRunnerProvider = Provider<ActionRunner>(ActionRunner.new);

class ActionRunner {
  ActionRunner(Ref ref) : _ref = ref;

  final Ref _ref;

  /// Returns a message for the user, or null. Throws [ImproperStep] if [step]
  /// cannot be done as written.
  Future<String?> run(
    Step step, {
    ActionScreen? screen,
    bool held = false,
    String? component,
  }) async {
    final (operation, arguments, nodeId, followUps) = step.isAddress
        ? (
            _operationAt(step.name),
            _withUrl(step.name, step.args),
            step.node,
            const <FollowUp>[],
          )
        : await _nodeOperation(step, component);
    return carryOut(
      operation,
      step,
      OperationRun(
        arguments,
        screen: screen,
        held: held,
        component: component,
        nodeId: nodeId,
        followUps: followUps,
      ),
    );
  }

  Operation _operationAt(String address) =>
      _ref.read(operationsRegistryProvider)[address] ??
      (throw ImproperStep('There is nothing at "$address"'));

  Future<(Operation, Map<String, Object?>, String, List<FollowUp>)>
  _nodeOperation(Step step, String? caller) async {
    await _ref.read(configProvider.future);
    final (:node, :action) = targetOf(
      step,
      await _ref.read(nodesProvider.future),
    );
    _requireOpenTo(step, node, action, caller);
    final scope = {
      'self': node.self,
      'settings': await valuesOfPack(_ref, HttpService.packOf(node.id)),
    };
    final address = '${_filled(action.operation, scope)}';
    final operation = _ref.read(operationsRegistryProvider)[address];
    if (operation == null) {
      throw ImproperStep(
        '"${step.name}" of ${node.name} runs "$address", '
        'which there is none of',
      );
    }
    return (
      operation,
      _withUrl(address, _arguments(action, step, scope)),
      node.id,
      [for (final next in action.then) _followUpOf(next, scope)],
    );
  }

  /// A step after an action, filled like it: an operation and what it gives.
  FollowUp _followUpOf(Step next, Map<String, Object?> scope) {
    final address = '${_filled(next.name, scope)}';
    return (
      address: address,
      args: _withUrl(address, {
        for (final MapEntry(:key, :value) in next.args.entries)
          key: _filled(value, scope),
      }),
    );
  }

  /// An action a node keeps private or protected is for that node and what
  /// is under it; one asked from outside, such as the web, is declined.
  void _requireOpenTo(Step step, Node node, Action action, String? caller) {
    final within =
        caller != null &&
        (caller == node.id || caller.startsWith('${node.id}/'));
    final open = switch (action.access) {
      NodeAccess.public => true,
      NodeAccess.protected => within,
      NodeAccess.private => caller == node.id,
    };
    if (!open) {
      throw ImproperStep('"${step.name}" of ${node.name} is not open to this');
    }
  }

  /// A web address is the `url` of the request it makes.
  Map<String, Object?> _withUrl(String address, Map<String, Object?> args) =>
      isWebAddress(address) ? {...args, 'url': address} : args;

  Map<String, Object?> _arguments(
    Action action,
    Step step,
    Map<String, Object?> scope,
  ) {
    return {
      for (final MapEntry(:key, :value) in action.bound.entries)
        key: _filled(value, scope),
      for (final name in action.args.keys)
        if (step.args.containsKey(name)) name: step.args[name],
    };
  }

  /// [value] with every template in it filled, however deep.
  Object? _filled(Object? value, Map<String, Object?> scope) => fillTemplates(
    value,
    (template) => readTemplate(_ref.read, template, scope),
  );

  /// Runs [operation] locally. The web editor overrides this to forward
  /// device operations to the TV, as the [step] that asked for them.
  @protected
  Future<String?> carryOut(
    Operation operation,
    Step step,
    OperationRun run,
  ) async {
    final message = await operation.run(run);
    for (final next in run.followUps) {
      await _followUp(next, run.nodeId);
    }
    return message;
  }

  /// Runs what comes after an action, through [carryOut] again so the web
  /// editor still sends the TV's work to the TV.
  Future<void> _followUp(FollowUp next, String? nodeId) {
    final operation = _operationAt(next.address);
    return carryOut(
      operation,
      Step(next.address, node: nodeId, args: {...next.args}),
      OperationRun(next.args, nodeId: nodeId),
    );
  }
}
