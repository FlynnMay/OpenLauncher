import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/packs/pack_secrets.dart';
import 'package:openlauncher/core/packs/pack_store.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/sources/source_request.dart';
import 'package:openlauncher/core/values/value_providers.dart';
import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/sources/source.dart';

class PackService {
  PackService(this._ref);

  final Ref _ref;

  PackStore get _store => _ref.read(packStoreProvider);

  Future<void> delete(String id) async {
    await _store.delete(id);
    await _ref.read(packSecretsProvider.notifier).forget(id);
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
    await _ref
        .read(packSecretsProvider.notifier)
        .set(
          packId!,
          leaf.path,
          value == null ? '' : FieldSpec.storedAs(value),
        );
  }

  Future<List<FieldHit>> options(
    String? packId,
    String? path,
    String? query,
  ) async {
    final leaf = await _fieldAt(packId, path);
    return _search(leaf?.spec, packId, '$packId:$path', query);
  }

  Future<List<FieldHit>> optionsOfField(String? fieldId, String? query) async {
    final packId = fieldId?.split(':').first;
    final name = fieldId?.split(':').last;
    final packs = await _ref.read(packsProvider.future);
    final spec = packs.find(packId)?.fields[name];
    return _search(spec, packId, '$fieldId', query);
  }

  Future<FieldLeaf?> _fieldAt(String? packId, String? path) async =>
      (await _ref.read(packsProvider.future)).find(packId)?.fieldAt(path);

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
    final fetch = await requestOf(
      _ref,
      (id: id, source: _asking(from.source.inPack(packId!), typed)),
      reactive: false,
      needsAllSettings: false,
    );
    final answer = await _ref.read(webFetcherProvider)(fetch);
    return [for (final row in from.source.rowsOf(answer)) ?from.hitFrom(row)];
  }

  Source _asking(Source source, String typed) => source.withAddress(
    '${Template.parse(source.address).fill(const {'query'}, (root) => root == 'query' ? Uri.encodeQueryComponent(typed) : null)}',
  );
}

final packServiceProvider = Provider<PackService>(PackService.new);
