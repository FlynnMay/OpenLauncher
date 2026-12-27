import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_protocol/protocol.dart';

export 'package:openlauncher_protocol/protocol.dart';

abstract interface class HostLink {
  Future<HostState> state();
  Stream<HostState> get states;

  Future<int> run(Edit edit, {int? basedOn});
  Future<int> undo();
  Future<int> redo();
  int get revision;
  Stream<EditLogEntry> get entries;
  Future<List<EditLogEntry>?> entriesAfter(int revision);

  Future<Uint8List?> packFile(Pack pack, String path);
  Future<String?> packPicture(String picture);
  Future<FileAddress> files();

  Future<Object?> fetch(SourceAt at);
  Future<void> forget(SourceAt at);
  Future<void> send(
    String? packId, {
    required String method,
    required String url,
    String? auth,
    Map<String, String> headers = const {},
    Object? body,
  });

  void report(DeviceReport report);
}

final hostLinkProvider = Provider<HostLink>(
  (ref) => throw StateError('This app has no link to a host'),
);

final hostStateProvider = AsyncNotifierProvider<HostPart<HostState>, HostState>(
  () => HostPart((state) => state),
);

class HostPart<T> extends AsyncNotifier<T> {
  HostPart(this._of);

  final T Function(HostState state) _of;

  @override
  Future<T> build() async {
    final link = ref.watch(hostLinkProvider);
    HostState? latest;
    final heard = link.states.listen((next) {
      latest = next;
      final part = _of(next);
      if (!identical(part, state.value)) state = AsyncData(part);
    });
    ref.onDispose(heard.cancel);
    final first = await link.state();
    return _of(latest ?? first);
  }
}

final fileAddressProvider = FutureProvider<FileAddress>(
  (ref) => ref.watch(hostLinkProvider).files(),
);

final observedReportProvider = FutureProvider<DeviceReport?>((ref) => null);
