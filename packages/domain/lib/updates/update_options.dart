import 'package:meta/meta.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/save/app_version.dart';

enum UpdateMode { off, notify, auto }

@immutable
class UpdateOptions {
  const UpdateOptions({this.mode = UpdateMode.notify});

  final UpdateMode mode;

  static const options = [
    Field(
      'mode',
      'Automatic updates',
      FieldType.choice,
      defaultValue: 'notify',
      choices: {'off': 'Off', 'notify': 'Notify', 'auto': 'Install'},
    ),
  ];

  factory UpdateOptions.fromJson(Map<Object?, Object?> json) => UpdateOptions(
    mode: UpdateMode.values.asNameMap()[json['mode']] ?? UpdateMode.notify,
  );

  Map<String, Object?> toJson() => {'mode': mode.name};
}

List<int>? versionNumbers(String version) {
  final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(version.trim());
  if (match == null) return null;
  return [for (var part = 1; part <= 3; part++) int.parse(match[part]!)];
}

bool isLaterVersion(String version, String than) {
  final a = versionNumbers(version), b = versionNumbers(than);
  if (a == null || b == null) return false;
  for (var part = 0; part < 3; part++) {
    if (a[part] != b[part]) return a[part] > b[part];
  }
  return false;
}

@immutable
class Release {
  const Release({
    required this.version,
    required this.apk,
    required this.bytes,
    this.sha256,
    this.notes = '',
  });

  final String version;
  final Uri apk;
  final int bytes;

  final String? sha256;
  final String notes;

  static Release? fromGitHub(Object? json) {
    if (json case {
      'tag_name': final String tag,
      'assets': final List<Object?> assets,
    }) {
      final numbers = versionNumbers(tag);
      if (numbers == null) return null;
      for (final asset in assets) {
        if (asset
            case {
              'name': final String name,
              'browser_download_url': final String url,
              'size': final int bytes,
            }
            when name.endsWith('.apk')) {
          return Release(
            version: numbers.join('.'),
            apk: Uri.parse(url),
            bytes: bytes,
            sha256: switch (asset['digest']) {
              final String digest when digest.startsWith('sha256:') =>
                digest.substring(7).toLowerCase(),
              _ => null,
            },
            notes: switch (json['body']) {
              final String body => body.trim(),
              _ => '',
            },
          );
        }
      }
    }
    return null;
  }
}

enum UpdateStatus { idle, checking, downloading, installing, failed }

@immutable
class UpdateState {
  const UpdateState({
    this.current = appVersion,
    this.latest,
    this.notes = '',
    this.status = UpdateStatus.idle,
    this.progress = 0,
    this.error,
  });

  final String current;

  final String? latest;

  final String notes;
  final UpdateStatus status;

  final double progress;

  final String? error;

  bool get available => latest != null && isLaterVersion(latest!, current);

  bool get busy =>
      status == UpdateStatus.checking ||
      status == UpdateStatus.downloading ||
      status == UpdateStatus.installing;

  String get summary => switch (status) {
    UpdateStatus.checking => 'Checking for updates…',
    UpdateStatus.downloading =>
      'Downloading $latest: ${(progress * 100).round()}%',
    UpdateStatus.installing => 'Installing $latest…',
    UpdateStatus.failed => error ?? 'Something went wrong.',
    UpdateStatus.idle =>
      available
          ? 'Version $latest is available'
          : latest == null
          ? 'Version $current'
          : 'Version $current is the latest',
  };

  UpdateState doing(UpdateStatus status, {double progress = 0}) => UpdateState(
    current: current,
    latest: latest,
    notes: notes,
    status: status,
    progress: progress,
  );

  UpdateState failed(String error) => UpdateState(
    current: current,
    latest: latest,
    notes: notes,
    status: UpdateStatus.failed,
    error: error,
  );

  factory UpdateState.fromJson(Object? json) => switch (json) {
    final Map<Object?, Object?> json => UpdateState(
      current: json['current'] is String ? json['current']! as String : '',
      latest: json['latest'] is String ? json['latest']! as String : null,
      notes: json['notes'] is String ? json['notes']! as String : '',
      status:
          UpdateStatus.values.asNameMap()[json['status']] ?? UpdateStatus.idle,
      progress: json['progress'] is num
          ? (json['progress']! as num).toDouble()
          : 0,
      error: json['error'] is String ? json['error']! as String : null,
    ),
    _ => const UpdateState(),
  };

  Map<String, Object?> toJson() => {
    'current': current,
    'latest': latest,
    'available': available,
    'notes': notes,
    'status': status.name,
    'progress': progress,
    'error': error,
  };

  @override
  bool operator ==(Object other) =>
      other is UpdateState &&
      other.current == current &&
      other.latest == latest &&
      other.notes == notes &&
      other.status == status &&
      other.progress == progress &&
      other.error == error;

  @override
  int get hashCode =>
      Object.hash(current, latest, notes, status, progress, error);
}
