import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';

@immutable
class HostState {
  const HostState({
    required this.config,
    this.packs = const [],
    this.secrets = const {},
    this.secretsVersion = 0,
  });

  factory HostState.fromJson(
    Json json, {
    required String Function(String id) fileAt,
  }) {
    final config = LauncherConfig(
      layout: Layout.fromJson(jsonObject(json['layout'])),
    ).patched(jsonObject(json['config']));
    return HostState(
      config: config.copyWith(
        ownLayout: json['ownLayout'] != false,
        wallpapers: config.wallpapers.map(fileAt).toList(),
      ),
      packs: [
        if (json['packs'] case final List<Object?> packs)
          for (final pack in packs) ?Pack.fromJson(pack),
      ],
      secrets: {
        for (final MapEntry(:key, :value) in jsonObject(
          json['secrets'],
        ).entries)
          if (value is List) key: {...value.whereType<String>()},
      },
      secretsVersion: jsonOptional<int>(json, 'secretsVersion') ?? 0,
    );
  }

  static const keys = [
    'layout',
    'ownLayout',
    'config',
    'packs',
    'secrets',
    'secretsVersion',
  ];

  final LauncherConfig config;
  final List<Pack> packs;
  final Map<String, Set<String>> secrets;
  final int secretsVersion;

  Json toJson({
    required Layout layout,
    required String Function(String path) fileId,
  }) => {
    'layout': layout.toJson(),
    'ownLayout': config.ownLayout,
    'config': {
      ...config.open,
      'wallpapers': config.wallpapers.map(fileId).toList(),
    },
    'packs': [for (final pack in packs) pack.toJson()],
    'secrets': {
      for (final MapEntry(:key, :value) in secrets.entries) key: value.toList(),
    },
    'secretsVersion': secretsVersion,
  };
}
