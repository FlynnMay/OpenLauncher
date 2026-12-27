import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_host/json_file.dart';

typedef Secrets = Map<String, Map<String, String>>;

abstract interface class SecretStore {
  Future<Secrets> load();
  Future<void> save(Secrets secrets);
}

class FileSecretStore implements SecretStore {
  FileSecretStore(Folder folder) : _file = JsonFile(folder, 'secrets.json');

  final JsonFile _file;

  @override
  Future<Secrets> load() async => {
    for (final MapEntry(key: pack, :value) in jsonStringKeyed(
      await _file.read(),
    ).entries)
      pack: {
        for (final MapEntry(:key, :value) in jsonStringKeyed(value).entries)
          if (value is String) key: value,
      },
  };

  @override
  Future<void> save(Secrets secrets) => _file.write(secrets);
}

class MemorySecretStore implements SecretStore {
  MemorySecretStore([this._secrets = const {}]);

  Secrets _secrets;

  @override
  Future<Secrets> load() async => _secrets;

  @override
  Future<void> save(Secrets secrets) async => _secrets = secrets;
}

class PackSecrets {
  PackSecrets(this._store);

  final SecretStore _store;
  Future<void> _turn = Future.value();
  Secrets? _all;
  int version = 0;

  Future<Secrets> all() async => _all ??= await _store.load();

  Future<Map<String, String>> of(String? pack) async =>
      (await all())[pack] ?? const {};

  Future<void> set(String pack, String path, String? value) => _update(
    (all) => {
      ...all,
      pack: {...?all[pack], path: value ?? ''}
        ..removeWhere((_, value) => value.isEmpty),
    }..removeWhere((_, values) => values.isEmpty),
  );

  Future<void> forget(String pack) => _update((all) => {...all}..remove(pack));

  Future<void> _update(Secrets Function(Secrets all) change) {
    final turn = _turn.then((_) async {
      final next = change(await all());
      _all = next;
      version++;
      await _store.save(next);
    });
    _turn = turn.catchError((Object _) {});
    return turn;
  }
}
