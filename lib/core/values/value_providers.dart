import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/host/host_link.dart';
import 'package:openlauncher_domain/sources/source.dart';

final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final tickProvider = Provider.autoDispose.family<DateTime, bool>((
  ref,
  everySecond,
) {
  final now = ref.watch(nowProvider)();
  final left = everySecond
      ? 1000 - now.millisecond
      : 60000 - now.second * 1000 - now.millisecond;
  final next = Timer(Duration(milliseconds: left), ref.invalidateSelf);
  ref.onDispose(next.cancel);
  return now;
});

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
