import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/nodes/node_data.dart';
import 'package:openlauncher/core/variables/scope.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';

final valueProvider = Provider.autoDispose.family<Object?, String>(
  (ref, root) =>
      ref.watch(nodeDataProvider(root)) ??
      ref.watch(componentDataProvider(root)),
);

final templateProvider = Provider.autoDispose.family<String, String>(
  (ref, source) => valueText(readTemplate(ref.watch, source, const {})),
);
