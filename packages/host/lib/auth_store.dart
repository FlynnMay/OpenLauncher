import 'package:meta/meta.dart';
import 'package:openlauncher_host/json_file.dart';

@immutable
class TrustedDevice {
  const TrustedDevice({
    required this.id,
    required this.tokenHash,
    required this.label,
    required this.added,
    required this.lastSeen,
  });

  final String id;
  final String tokenHash;
  final String label;
  final DateTime added;
  final DateTime lastSeen;

  TrustedDevice seenAt(DateTime when) => TrustedDevice(
    id: id,
    tokenHash: tokenHash,
    label: label,
    added: added,
    lastSeen: when,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'tokenHash': tokenHash,
    'label': label,
    'added': added.toIso8601String(),
    'lastSeen': lastSeen.toIso8601String(),
  };

  Map<String, Object?> forEditor() => {
    'id': id,
    'label': label,
    'added': added.toIso8601String(),
    'lastSeen': lastSeen.toIso8601String(),
  };

  static TrustedDevice? fromJson(Object? json) {
    if (json case {
      'id': final String id,
      'tokenHash': final String tokenHash,
      'label': final String label,
      'added': final String added,
      'lastSeen': final String lastSeen,
    }) {
      final addedAt = DateTime.tryParse(added);
      final seenAt = DateTime.tryParse(lastSeen);
      if (addedAt == null || seenAt == null) return null;
      return TrustedDevice(
        id: id,
        tokenHash: tokenHash,
        label: label,
        added: addedAt,
        lastSeen: seenAt,
      );
    }
    return null;
  }
}

abstract interface class AuthStore {
  Future<List<TrustedDevice>> load();
  Future<void> save(List<TrustedDevice> devices);
}

class FileAuthStore implements AuthStore {
  FileAuthStore(Folder folder) : _file = JsonFile(folder, 'auth.json');

  final JsonFile _file;

  @override
  Future<List<TrustedDevice>> load() async => [
    if (await _file.read() case {'devices': final List<Object?> devices})
      for (final device in devices) ?TrustedDevice.fromJson(device),
  ];

  @override
  Future<void> save(List<TrustedDevice> devices) => _file.write({
    'devices': [for (final device in devices) device.toJson()],
  });
}

class MemoryAuthStore implements AuthStore {
  List<TrustedDevice> _devices = const [];

  @override
  Future<List<TrustedDevice>> load() async => _devices;

  @override
  Future<void> save(List<TrustedDevice> devices) async =>
      _devices = List.unmodifiable(devices);
}
