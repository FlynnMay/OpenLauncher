import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/sources/source_request.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';

final webReadProvider = FutureProvider.autoDispose.family<WebRead, SourceAt>((
  ref,
  at,
) async {
  final pack = (await ref.watch(packsProvider.future)).find(at.source.pack);
  await valuesOfPack(ref, pack?.id);
  final values = ref.watch(packValuesProvider)[pack?.id] ?? const {};
  final (secrets, version) = await ref.watch(
    hostStateProvider.selectAsync(
      (state) => (state.secrets[pack?.id], state.secretsVersion),
    ),
  );
  return (
    fetch: at.request(pack, values, secrets ?? const {}),
    at: at,
    secrets: version,
  );
}, retry: (_, _) => null);

final sourceValueProvider = FutureProvider.autoDispose
    .family<Object?, SourceAt>((ref, at) async {
      final source = at.source;
      if (!source.answeredHere) {
        return ref.watch(
          webValueProvider(await ref.watch(webReadProvider(at).future)).future,
        );
      }
      if (source.every case final every?) {
        final again = Timer(Duration(seconds: every), ref.invalidateSelf);
        ref.onDispose(again.cancel);
      }
      final endpoint = ref.watch(sourceEndpointsProvider)[source.endpoint];
      if (endpoint == null) {
        throw UnsupportedError('Nothing at ${source.address}');
      }
      return endpoint(ref, source.watch);
    }, retry: (_, _) => null);

final sourceRowsProvider = FutureProvider.autoDispose
    .family<List<Object?>, SourceAt>(
      (ref, at) async =>
          at.source.rowsOf(await ref.watch(sourceValueProvider(at).future)),
      retry: (_, _) => null,
    );

Future<void> fetchSourceAgain(Ref ref, String? nodeId, String name) async {
  final pack = (await ref.read(packsProvider.future)).ownerOf(nodeId);
  final source = pack?.sources[name];
  if (source == null || source.answeredHere) return;
  final at = (id: '${pack!.id}:$name', source: source);
  final read = await ref.read(webReadProvider(at).future);
  await ref.read(hostLinkProvider).forget(at);
  ref.invalidate(webValueProvider(read));
}

const retryAfterFailure = Duration(seconds: 30);

typedef WebRead = ({WebFetch fetch, SourceAt at, int secrets});

final webValueProvider = FutureProvider.autoDispose.family<Object?, WebRead>((
  ref,
  read,
) async {
  final interval = Duration(seconds: read.fetch.every);
  try {
    final value = await ref.watch(hostLinkProvider).fetch(read.at);
    _fetchAgainAfter(ref, interval);
    return value;
  } on Object {
    _fetchAgainAfter(
      ref,
      interval < retryAfterFailure ? interval : retryAfterFailure,
    );
    rethrow;
  }
}, retry: (_, _) => null);

void _fetchAgainAfter(Ref ref, Duration delay) {
  if (!ref.mounted) return;
  final again = Timer(delay, ref.invalidateSelf);
  ref.onDispose(again.cancel);
}
