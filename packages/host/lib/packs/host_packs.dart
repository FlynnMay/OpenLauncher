import 'dart:convert';

import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/nodes/overrides.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/sources/source_request.dart';
import 'package:openlauncher_host/json_file.dart';
import 'package:openlauncher_host/packs/pack_secrets.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:openlauncher_host/web_fetcher.dart';

class HostPacks {
  HostPacks(this.store, this.secrets, this._fetcher, this._overrides);

  final PackStore store;
  final PackSecrets secrets;
  final WebFetcher _fetcher;
  final Future<Overrides> Function() _overrides;
  Future<List<Pack>>? _installed;
  Future<Packs>? _all;

  Future<Packs> all() => _all ??= _read();

  void readAgain() {
    _installed = null;
    _all = null;
  }

  Future<List<Pack>> installed() => _installed ??= _list();

  Future<List<Pack>> _list() async {
    try {
      return await store.list();
    } on Object catch (error) {
      hostLog('Packs unreadable: $error');
      return const [];
    }
  }

  Future<Packs> _read() async =>
      Packs.read(await installed(), (pack, path) async {
        final bytes = await store.read(pack, path);
        return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
      });

  Future<Map<String, Object?>> valuesOf(Pack? pack) async =>
      pack == null ? const {} : pack.valuesWith((await _overrides())[pack.id]);

  Future<void> delete(String id) async {
    await store.delete(id);
    await secrets.forget(id);
  }

  Future<void> setSecret(String? packId, String? path, Object? value) async {
    final leaf = await _fieldAt(packId, path);
    if (leaf == null || !leaf.secret) {
      throw const FormatException('"pack" and "key" must name a secret');
    }
    if (value != null && FieldSpec.isBlank(value)) {
      throw const FormatException('A secret cannot be blank; delete it');
    }
    if (value != null && !leaf.spec.accepts(value)) {
      throw FormatException('"value" does not fit $path');
    }
    await secrets.set(
      packId!,
      leaf.path,
      value == null ? null : FieldSpec.storedAs(value),
    );
  }

  Future<List<FieldHit>> options(
    String? packId,
    String? path,
    String? query,
  ) async => _search(
    (await _fieldAt(packId, path))?.spec,
    packId,
    '$packId:$path',
    query,
  );

  Future<List<FieldHit>> optionsOfField(String? fieldId, String? query) async =>
      _search(
        (await all()).fields[fieldId],
        Packs.idIn(fieldId),
        '$fieldId',
        query,
      );

  Future<Object?> fetch(SourceAt at) async =>
      _fetcher.fetch(await requestFor(at));

  Future<void> forget(SourceAt at) async =>
      _fetcher.forget(await requestFor(at));

  Future<WebFetch> requestFor(SourceAt at, {bool complete = true}) async {
    final pack = (await all()).find(at.source.pack);
    final values = await valuesOf(pack);
    final secrets = await this.secrets.of(pack?.id);
    final request = at.request(pack, values, complete ? secrets.keys : null);
    final profile = at.source.auth;
    if (profile == null) return request;
    final headers = pack?.headersFor(
      profile,
      request.address,
      values: values,
      secrets: secrets,
    );
    if (headers == null) {
      throw SourceNotReady(
        '"$profile" will not sign a request to ${request.address}',
      );
    }
    return request.withHeaders(headers);
  }

  Future<void> send(
    String? packId, {
    required String method,
    required String url,
    String? auth,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    final address = WebFetch.addressOf(url);
    if (address == null) throw FormatException('"$url" is not a web address');
    await _fetcher.send(
      method,
      address,
      headers: {...headers, ...await _signature(packId, auth, address)},
      body: body,
    );
  }

  Future<Map<String, String>> _signature(
    String? packId,
    String? auth,
    Uri address,
  ) async {
    if (auth == null || auth.isEmpty) return const {};
    final pack = (await all()).find(packId);
    if (pack == null || !pack.auth.containsKey(auth)) {
      throw FormatException('${packId ?? 'This'} has no auth "$auth"');
    }
    return pack.headersFor(
          auth,
          address,
          values: await valuesOf(pack),
          secrets: await secrets.of(packId),
        ) ??
        (throw FormatException('"$auth" will not sign a request to $address'));
  }

  Future<FieldLeaf?> _fieldAt(String? packId, String? path) async =>
      (await all()).find(packId)?.fieldAt(path);

  Future<List<FieldHit>> _search(
    FieldSpec? spec,
    String? packId,
    String id,
    String? query,
  ) async {
    final from = spec?.from;
    if (from == null) {
      throw const FormatException('The field must be a choice from the web');
    }
    final typed = (query ?? '').trim();
    if (typed.length < from.leastTyped) {
      throw FormatException('"q" must be at least ${from.leastTyped} long');
    }
    final request = await requestFor((
      id: id,
      source: _asking(from.source.inPack(packId!), typed),
    ), complete: false);
    final answer = await _fetcher.fetchOnce(request);
    return [for (final row in from.source.rowsOf(answer)) ?from.hitFrom(row)];
  }

  Source _asking(Source source, String typed) => source.withAddress(
    '${Template.parse(source.address).fill(const {'query'}, (root) => root == 'query' ? Uri.encodeQueryComponent(typed) : null)}',
  );
}
