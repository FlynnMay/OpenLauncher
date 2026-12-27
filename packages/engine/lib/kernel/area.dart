import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/sources/source_endpoint.dart';

typedef Reporting = FutureOr<DeviceReport> Function(
  Ref ref,
  DeviceReport report,
);

class Area {
  const Area(
    this.name, {
    this.operations = _none,
    this.sources = const {},
    this.running = const [],
    this.report = _nothingMore,
    this.layers = const [],
  });

  final String name;
  final List<Operation> Function(Ref ref) operations;
  final Map<String, SourceEndpoint> sources;
  final List<ProviderListenable<void>> running;
  final Reporting report;
  final List<Widget> layers;

  static List<Operation> _none(Ref ref) => const [];

  static DeviceReport _nothingMore(Ref ref, DeviceReport report) => report;
}

final areasProvider = Provider<List<Area>>((ref) => const []);

final operationsProvider = Provider<Operations>(
  (ref) => Operations([
    for (final area in ref.watch(areasProvider)) ...area.operations(ref),
    webOperation(() => ref.read(hostLinkProvider)),
  ]),
);

final sourceEndpointsProvider = Provider<Map<String, SourceEndpoint>>(
  (ref) => {for (final area in ref.watch(areasProvider)) ...area.sources},
);
