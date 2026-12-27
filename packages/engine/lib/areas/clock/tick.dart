import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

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
