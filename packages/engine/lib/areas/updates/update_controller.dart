import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_engine/areas/clock/tick.dart';
import 'package:openlauncher_engine/areas/updates/update_source.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

final updateStateProvider = Provider<UpdateState>(
  (ref) => switch (ref.watch(observedReportProvider).value) {
    final observed? => UpdateState.fromJson(observed.update),
    null => ref.watch(updateControllerProvider),
  },
);

class UpdateController extends Notifier<UpdateState> {
  Release? _latest;

  @override
  UpdateState build() => const UpdateState();

  UpdateSource get _source => ref.read(updateSourceProvider);

  Future<String> check() async {
    if (state.busy) return _busy;
    state = state.doing(UpdateStatus.checking);
    try {
      _latest = await _source.latest();
    } on Object catch (error) {
      state = state.failed('$error');
      return 'Could not check for updates\n$error';
    }
    state = UpdateState(latest: _latest?.version, notes: _latest?.notes ?? '');
    if (state.available) {
      return 'Update available\n'
          'OpenLauncher ${state.latest} can be installed.';
    }
    unawaited(_source.discard().catchError((Object _) {}));
    return 'Up to date\nOpenLauncher ${state.current} is the latest version.';
  }

  Future<String> install() async {
    if (state.busy) return _busy;
    if (!state.available) {
      final said = await check();
      if (!state.available) return said;
    }
    final release = _latest!;
    state = state.doing(UpdateStatus.downloading);
    final String path;
    try {
      path = await _source.download(release, (progress) {
        final shown = (progress * 100).floor() / 100;
        if (shown != state.progress) {
          state = state.doing(UpdateStatus.downloading, progress: shown);
        }
      });
    } on Object catch (error) {
      return _failed('$error');
    }
    state = state.doing(UpdateStatus.installing, progress: 1);
    try {
      return _failed(
        await ref.needed((has) => has.updates).installUpdate(path),
      );
    } on Object catch (error) {
      return _failed('$error');
    }
  }

  static const _busy = 'Busy\nAn update is already being worked on.';

  String _failed(String error) {
    state = state.failed(error);
    return 'The update was not installed\n$error';
  }
}

const firstUpdateCheck = Duration(seconds: 30);
const updateCheckEvery = Duration(hours: 24);

const autoInstallIdle = Duration(minutes: 5);

final updateScheduleProvider = Provider<void>((ref) {
  final mode = ref.watch(
    configProvider.select((config) => config.value?.updates.mode),
  );
  if (mode == null || mode == UpdateMode.off) return;
  final updates = ref.read(updateControllerProvider.notifier);
  final first = Timer(firstUpdateCheck, updates.check);
  final daily = Timer.periodic(updateCheckEvery, (_) => updates.check());
  ref
    ..onDispose(first.cancel)
    ..onDispose(daily.cancel);
  if (mode != UpdateMode.auto) return;

  final now = ref.read(nowProvider);
  var lastKey = now();
  bool onKey(KeyEvent event) {
    lastKey = now();
    return false;
  }

  HardwareKeyboard.instance.addHandler(onKey);
  final idle = Timer.periodic(const Duration(minutes: 1), (_) {
    final update = ref.read(updateControllerProvider);
    if (!update.available || update.status != UpdateStatus.idle) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (now().difference(lastKey) < autoInstallIdle) return;
    updates.install();
  });
  ref
    ..onDispose(() => HardwareKeyboard.instance.removeHandler(onKey))
    ..onDispose(idle.cancel);
});
