import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/sources/source_endpoint_registry.dart';
import 'package:openlauncher/core/sources/source_request.dart';
import 'package:openlauncher/core/values/value_providers.dart';
import 'package:openlauncher_domain/sources/source.dart';

final sourceValueProvider = FutureProvider.autoDispose
    .family<Object?, SourceAt>((ref, at) async {
      final source = at.source;
      if (!source.answeredHere) {
        return ref.watch(webValueProvider(await requestOf(ref, at)).future);
      }
      if (source.every case final every?) {
        final again = Timer(Duration(seconds: every), ref.invalidateSelf);
        ref.onDispose(again.cancel);
      }
      final endpoint = sourceEndpointRegistry[source.endpoint];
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
