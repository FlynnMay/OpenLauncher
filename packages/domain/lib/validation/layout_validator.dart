import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:openlauncher_domain/tree/screen.dart';
import 'package:openlauncher_domain/validation/layout_rules.dart';

class LayoutProblem {
  const LayoutProblem(this.ruleName, this.message, {this.nodeId});

  final String ruleName;
  final String message;

  final String? nodeId;

  @override
  bool operator ==(Object other) =>
      other is LayoutProblem &&
      other.ruleName == ruleName &&
      other.nodeId == nodeId &&
      other.message == message;

  @override
  int get hashCode => Object.hash(ruleName, nodeId, message);

  @override
  String toString() => message;
}

class LayoutContext {
  LayoutContext(this.layout);

  final Layout layout;

  late final Map<String, int> nodeCountsById = () {
    final counts = <String, int>{};
    for (final node in layout.all) {
      counts[node.id] = (counts[node.id] ?? 0) + 1;
    }
    return counts;
  }();
}

class NodeVisit {
  const NodeVisit({
    required this.context,
    required this.screen,
    required this.node,
    required this.parent,
    required this.depth,
  });

  final LayoutContext context;
  final Screen screen;
  final Node node;
  final Node? parent;

  final int depth;
}

abstract class LayoutRule {
  const LayoutRule();

  String get name;

  Iterable<LayoutProblem> checkLayout(LayoutContext context) => const [];

  Iterable<LayoutProblem> checkNode(NodeVisit visit) => const [];
}

class LayoutValidator {
  const LayoutValidator([this.rules = standardLayoutRules]);

  final List<LayoutRule> rules;

  Set<LayoutProblem> validateLayout(Layout layout) {
    final context = LayoutContext(layout);
    return {
      for (final rule in rules) ...rule.checkLayout(context),
      for (final visit in _visits(context)) ..._nodeProblems(visit),
    };
  }

  Set<LayoutProblem> validateNodeAndBelow(Layout layout, String nodeId) {
    final context = LayoutContext(layout);
    final below = layout.node(nodeId)?.all.toSet() ?? const <Node>{};
    return {
      for (final visit in _visits(context))
        if (below.contains(visit.node)) ..._nodeProblems(visit),
    };
  }

  List<LayoutProblem> problemsAdded({
    required Layout before,
    required Layout after,
  }) => validateLayout(after).difference(validateLayout(before)).toList();

  Iterable<LayoutProblem> _nodeProblems(NodeVisit visit) => [
    for (final rule in rules) ...rule.checkNode(visit),
  ];

  Iterable<NodeVisit> _visits(LayoutContext context) sync* {
    for (final screen in context.layout.screens) {
      yield* _walk(context, screen, screen.root, null, 1);
    }
  }

  Iterable<NodeVisit> _walk(
    LayoutContext context,
    Screen screen,
    Node node,
    Node? parent,
    int depth,
  ) sync* {
    final here = node.isOverlay ? 1 : depth;
    yield NodeVisit(
      context: context,
      screen: screen,
      node: node,
      parent: parent,
      depth: here,
    );
    final belowDepth = node.isInstance ? here : here + 1;
    for (final child in node.children) {
      yield* _walk(context, screen, child, node, belowDepth);
    }
  }
}
