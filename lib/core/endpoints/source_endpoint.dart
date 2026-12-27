import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

typedef SourceEndpoint = FutureOr<Object?> Function(Ref ref, bool watch);

T readOrWatch<T>(Ref ref, ProviderListenable<T> provider, bool watch) =>
    watch ? ref.watch(provider) : ref.read(provider);
