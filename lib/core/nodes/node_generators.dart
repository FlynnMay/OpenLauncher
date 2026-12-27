import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/sources/pack_nodes.dart';
import 'package:openlauncher_domain/nodes/node.dart';

typedef NodeGenerator = Future<List<Node>> Function(Ref ref);

final List<NodeGenerator> nodeGenerators = [
  (ref) => ref.watch(packNodesProvider.future),
  (ref) => ref.watch(configProvider.selectAsync((config) => config.nodes)),
];
