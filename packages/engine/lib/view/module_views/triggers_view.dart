import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_engine/areas/screens/settings_screen.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/focus/focus_view.dart';

Step filledStep(Step step, Watch watch, Map<String, Object?> scope) {
  Object? filled(Object? value) => value is String && value.contains('{{')
      ? readTemplate(watch, value, scope)
      : value;
  return Step(
    step.name,
    node: switch (filled(step.node)) {
      final String node when node.isNotEmpty => node,
      _ => null,
    },
    args: {
      for (final MapEntry(:key, :value) in step.args.entries)
        key: filled(value),
    },
  );
}

Node offeredIn(Node container, Watch watch, Iterable<Node> nodes) {
  final scope = scopeOf(watch, container.id, container.vars, const {}).inner;
  bool proper(Node node) => (node.on[Trigger.press] ?? const []).every(
    (step) => isProper(filledStep(step, watch, scope), nodes),
  );
  Node pruned(Node node) => node.copyWith(
    children: [
      for (final child in node.children)
        if (proper(child)) pruned(child),
    ],
  );
  return pruned(container);
}

List<Node> offeredFor(Node container, Watch watch, Iterable<Node> nodes) => [
  for (final node in offeredIn(container, watch, nodes).all.skip(1))
    if (node.on[Trigger.press]?.isNotEmpty ?? false) node,
];

Future<void> runChain(
  BuildContext context,
  WidgetRef ref,
  List<Step> steps,
  String component,
) async {
  if (steps.isEmpty) return;
  final actions = ref.read(actionRunnerProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  for (final step in steps) {
    if (!context.mounted) return;
    try {
      await actions.run(step, component: component);
    } on ImproperStep catch (error) {
      messenger?.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class TileActions {
  TileActions(
    this._context,
    this._ref,
    this.triggers, {
    this.component,
    this.scope = const {},
    this.popup,
  });

  final BuildContext _context;
  final WidgetRef _ref;
  final Triggers triggers;

  final Map<String, Object?> scope;

  final String? component;

  final String? popup;

  bool has(Trigger trigger) => triggers[trigger]?.isNotEmpty ?? false;

  RemoteCalls get remote => (
    press: () => fire(Trigger.press),
    hold: has(Trigger.hold)
        ? (bool held) => fire(Trigger.hold, held: held)
        : null,
    focus: has(Trigger.focus) || has(Trigger.blur)
        ? (bool focused) => fire(focused ? Trigger.focus : Trigger.blur)
        : null,
  );

  Future<void> fire(Trigger trigger, {bool held = false}) async {
    final steps = triggers[trigger] ?? const [];
    if (steps.isEmpty || !_context.mounted) return;
    final messenger = ScaffoldMessenger.of(_context);
    final navigator = Navigator.of(_context);
    final actions = _ref.read(actionRunnerProvider);
    final closed = popup != null && trigger == Trigger.press;
    void close() {
      if (popup case final id?) {
        _ref.read(runtimeVarsProvider.notifier).set(id, openVar, false);
      }
    }

    if (closed) close();
    final screen = _Screen(navigator);
    for (final step in steps) {
      final told = filledStep(step, _ref.read, scope);
      String? message;
      try {
        message = await actions.run(
          told,
          screen: screen,
          held: held,
          component: component,
        );
      } on Object catch (error) {
        final node = _ref.read(nodesProvider).value?.byId(told.node);
        final what = switch (node?.actions[step.name]?.label) {
          final String label when label.isNotEmpty => label.toLowerCase(),
          _ => step.name,
        };
        message = [
          'Could not $what',
          if (node != null) ' ${node.name}',
          ': ${error is FormatException ? error.message : error}',
        ].join();
      }
      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }
}

class _Screen implements ActionScreen {
  _Screen(this._navigator);

  final NavigatorState _navigator;

  @override
  Future<void> openSettings() async {
    if (_navigator.mounted) await SettingsScreen.open(_navigator);
  }
}
