import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

class VariableService {
  VariableService(this._ref);

  final Ref _ref;

  Future<String?> set({
    required String variable,
    required Object? value,
    String? of,
    String? component,
  }) async {
    final target = of == null ? component : _idOf(of);
    if (target == null) return null;
    _ref
        .read(runtimeVarsProvider.notifier)
        .set(target, variable, _evaluated(value));
    return null;
  }

  String _idOf(String name) =>
      _ref.read(currentScreenProvider)?.find(name)?.id ?? name;

  Object? _evaluated(Object? value) => switch (value) {
    final String text when text.contains('{{') => readTemplate(
      _ref.read,
      text,
      const {},
    ),
    _ => value,
  };
}

final variableServiceProvider = Provider<VariableService>(VariableService.new);

final variablesArea = Area(
  'variables',
  operations: (ref) => [
    Operation(
      address: 'launcher://variables/set',
      label: "Set a node's variable",
      args: const {'var': [], 'value': [], 'of': []},
      requiredArgs: const {'var'},
      run: (call) => ref
          .read(variableServiceProvider)
          .set(
            variable: call.required('var'),
            value: call.args['value'],
            of: call.arg('of'),
            component: call.component,
          ),
    ),
  ],
);
