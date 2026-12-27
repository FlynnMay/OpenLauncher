import 'dart:convert';

import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/sources/source.dart';

class SourceNotReady implements Exception {
  const SourceNotReady(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

extension SourceRequest on SourceAt {
  WebFetch request(
    Pack? pack,
    Map<String, Object?> values,
    Iterable<String>? secretsSet,
  ) {
    final missing = pack == null || secretsSet == null
        ? const <String>[]
        : pack.missing(values, secretsSet);
    if (missing.isNotEmpty) {
      throw SourceNotReady('${pack!.name} needs "${missing.first}"');
    }
    String fill(String text) =>
        Template.parse(text)
            .render((root) => root == 'settings' ? values : null);
    final address = WebFetch.addressOf(fill(source.address));
    if (address == null) {
      throw SourceNotReady('"${source.address}" is not a web address yet');
    }
    return WebFetch(
      id,
      address,
      source.every ?? 60,
      method: source.method,
      body: switch (source.body) {
        null => null,
        final String text => fill(text),
        final map => fill(jsonEncode(map)),
      },
    );
  }
}
