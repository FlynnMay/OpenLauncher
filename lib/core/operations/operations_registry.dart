import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher/core/operations/managers/access_operations.dart';
import 'package:openlauncher/core/operations/managers/app_operations.dart';
import 'package:openlauncher/core/operations/managers/input_operations.dart';
import 'package:openlauncher/core/operations/managers/layout_operations.dart';
import 'package:openlauncher/core/operations/managers/media_operations.dart';
import 'package:openlauncher/core/operations/managers/overlay_operations.dart';
import 'package:openlauncher/core/operations/managers/screen_operations.dart';
import 'package:openlauncher/core/operations/managers/settings_operations.dart';
import 'package:openlauncher/core/operations/managers/source_operations.dart';
import 'package:openlauncher/core/operations/managers/tv_settings_operations.dart';
import 'package:openlauncher/core/operations/managers/update_operations.dart';
import 'package:openlauncher/core/operations/managers/variable_operations.dart';
import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher/core/operations/operations_manager.dart';
import 'package:openlauncher/core/operations/web_operation.dart';
import 'package:openlauncher/core/services/services.dart';

class OperationsRegistry {
  OperationsRegistry(Iterable<OperationsManager> managers, {this.web}) {
    for (final manager in managers) {
      for (final operation in manager.operations) {
        if (!operation.address.startsWith('${manager.area}/')) {
          throw StateError('"${operation.address}" is not in ${manager.area}');
        }
        if (_byName.containsKey(operation.address)) {
          throw StateError('Two operations are named "${operation.address}"');
        }
        _byName[operation.address] = operation;
      }
    }
  }

  final _byName = <String, Operation>{};

  final Operation? web;

  Operation? operator [](String name) =>
      isWebAddress(name) ? web : _byName[name];

  Iterable<Operation> get all => _byName.values;

  Iterable<String> get areas => {for (final operation in all) operation.area};

  List<Operation> inArea(String area) => [
    for (final operation in all)
      if (operation.area == area) operation,
  ];
}

final operationsManagersProvider = Provider<List<OperationsManager>>((ref) {
  return [
    AppOperationsManager(ref.watch(appServiceProvider)),
    InputOperationsManager(ref.watch(inputServiceProvider)),
    MediaOperationsManager(ref.watch(mediaServiceProvider)),
    AccessOperationsManager(ref.watch(accessServiceProvider)),
    SettingsOperationsManager(),
    SourceOperationsManager(ref),
    TvSettingsOperationsManager(ref.watch(tvSettingsServiceProvider)),
    UpdateOperationsManager(ref),
    OverlayOperationsManager(ref.watch(overlayServiceProvider)),
    ScreenOperationsManager(ref.watch(screenServiceProvider)),
    VariableOperationsManager(ref.watch(variableServiceProvider)),
    LayoutOperationsManager(ref.watch(layoutServiceProvider)),
  ];
});

final operationsRegistryProvider = Provider<OperationsRegistry>(
  (ref) => OperationsRegistry(
    ref.watch(operationsManagersProvider),
    web: webOperation(() => ref.read(hostLinkProvider)),
  ),
);
