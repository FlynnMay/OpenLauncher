import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_capabilities/capabilities.dart';

export 'package:openlauncher_capabilities/capabilities.dart';

final capabilitiesProvider = Provider<Capabilities>(
  (ref) => const Capabilities(),
);

extension CapabilityReads on Ref {
  T needed<T extends Object>(T? Function(Capabilities has) which) =>
      which(read(capabilitiesProvider)) ??
      (throw UnsupportedError('This device cannot do that'));
}

class Watched<T> extends AsyncNotifier<T> {
  Watched(this._read, this._changes);

  final Future<T> Function(Capabilities has) _read;
  final Stream<void>? Function(Capabilities has) _changes;
  int _generation = 0;

  @override
  Future<T> build() {
    final has = ref.watch(capabilitiesProvider);
    final heard = _changes(has)?.listen((_) => _refresh(has));
    ref.onDispose(() => heard?.cancel());
    return _read(has);
  }

  Future<void> _refresh(Capabilities has) async {
    final generation = ++_generation;
    final next = await AsyncValue.guard(() => _read(has));
    if (ref.mounted && generation == _generation) state = next;
  }
}
