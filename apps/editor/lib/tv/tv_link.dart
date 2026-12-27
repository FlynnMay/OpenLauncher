import 'dart:async';

import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_editor/editing/editor_mode.dart';
import 'package:openlauncher_editor/editing/history.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/areas/areas.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_links/network_link.dart';

final List<Override> tvOverrides = [
  hostLinkProvider.overrideWith((ref) {
    final link = NetworkLink(
      ref.watch(hostClientProvider),
      () => ref.read(hostPageProvider.future),
      onRan: ref.read(historyProvider.notifier).recordChange,
    );
    ref.listen(hostPageProvider, (_, next) {
      if (next.value case final state?) link.hear(state.host);
    });
    ref.onDispose(link.close);
    return link;
  }),
  observedReportProvider.overrideWith(
    (ref) async => (await ref.watch(hostPageProvider.future)).report,
  ),
  areasProvider.overrideWithValue(allAreas),
  actionRunnerProvider.overrideWith(
    (ref) => TvActionRunner(
      ref,
      ref.watch(hostClientProvider),
      () => ref.read(editorModeProvider),
    ),
  ),
];

class TvActionRunner extends ActionRunner {
  TvActionRunner(super.ref, this._api, this._mode);

  final HostClient _api;
  final EditorMode Function() _mode;

  static bool _onTv(Operation operation) =>
      operation.onDevice ||
      operation.address.startsWith('${Operation.launcher}updates/') ||
      operation.address.startsWith('${Operation.launcher}sources/') ||
      isWebAddress(operation.address);

  @override
  Future<String?> carryOut(Operation operation, Step step, OperationRun run) =>
      switch (_mode()) {
        EditorMode.remote => _api.step(step),
        EditorMode.test when _onTv(operation) => Future.value(
          _wouldHaveDone(operation, run),
        ),
        EditorMode.edit when _onTv(operation) => _api.step(step),
        _ => super.carryOut(operation, step, run),
      };

  static String _wouldHaveDone(Operation operation, OperationRun run) {
    final label = operation.label;
    final what = label.substring(0, 1).toLowerCase() + label.substring(1);
    final given = run.args.entries.map((e) => '${e.key}: ${e.value}');
    return 'Test: would $what${given.isEmpty ? '' : ' (${given.join(', ')})'}';
  }
}
