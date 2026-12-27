import 'dart:async';

import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/app_version.dart';
import 'package:openlauncher_domain/save/migration.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/updates/update_options.dart';

enum ToastPosition { topLeft, topRight, bottomLeft, bottomRight }

@immutable
class ToastOptions {
  const ToastOptions({
    this.enabled = true,
    this.position = ToastPosition.topRight,
    this.seconds = 6,
  });

  final bool enabled;
  final ToastPosition position;

  final int seconds;

  static const options = [
    Field(
      'enabled',
      'Show notifications',
      FieldType.toggle,
      defaultValue: true,
    ),
    Field(
      'position',
      'Position',
      FieldType.choice,
      defaultValue: 'topRight',
      choices: {
        'topLeft': 'Top left',
        'topRight': 'Top right',
        'bottomLeft': 'Bottom left',
        'bottomRight': 'Bottom right',
      },
    ),
    Field(
      'seconds',
      'Duration (s)',
      FieldType.number,
      defaultValue: 6,
      min: 2,
      max: 30,
    ),
  ];

  factory ToastOptions.fromJson(Map<Object?, Object?> json) {
    final enabled = json['enabled'];
    final seconds = json['seconds'];
    return ToastOptions(
      enabled: enabled is bool ? enabled : true,
      position:
          ToastPosition.values.asNameMap()[json['position']] ??
          ToastPosition.topRight,
      seconds: seconds is num ? seconds.toInt().clamp(2, 30) : 6,
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'position': position.name,
    'seconds': seconds,
  };
}

@immutable
class LauncherConfig {
  LauncherConfig({
    Layout? layout,
    bool? ownLayout,
    this.overrides = const Overrides(),
    this.wallpapers = const [],
    this.wallpaperEvery = 0,
    this.toasts = const ToastOptions(),
    this.nodes = const [],
    this.prefabs = const [],
    this.updates = const UpdateOptions(),
  }) : layout = layout ?? Layout.blank(),
       ownLayout = ownLayout ?? layout != null;

  final Layout layout;

  final bool ownLayout;

  final Overrides overrides;

  final List<String> wallpapers;

  final int wallpaperEvery;

  static const maxWallpaperEvery = Duration.minutesPerDay * 7;
  static const maxWallpapers = 12;

  String? get wallpaper => wallpapers.firstOrNull;

  final ToastOptions toasts;
  final List<Node> nodes;
  final List<Prefab> prefabs;
  final UpdateOptions updates;

  Set<String> get pictureFiles {
    final pictures = [
      for (final set in overrides.values)
        Node(id: '').overridden(set).data[NodePicture.icon],
      for (final node in [...nodes, ...layout.all]) node.data[NodePicture.icon],
    ];
    return {for (final picture in pictures) ?NodePicture.fileId(picture)};
  }

  static const launcherNode = 'launcher';

  Map<String, Object?> get launcherVariables => {
    'wallpapers': wallpapers,
    'wallpaperEvery': wallpaperEvery,
    'toasts': toasts.toJson(),
    'updates': updates.toJson(),
  };

  static final _defaults = LauncherConfig().launcherVariables;

  Overrides get _launcherOverrides =>
      const Overrides().withValues(launcherNode, {
        for (final MapEntry(:key, :value) in launcherVariables.entries)
          if (!jsonEquals(value, _defaults[key])) key: {'value': value},
      }, module: variablesModule.name);

  static const openKeys = [
    'toasts',
    'updates',
    'nodes',
    'prefabs',
    'overrides',
    'wallpaperEvery',
    ...fileKeys,
  ];

  static const fileKeys = ['wallpapers'];

  static const maxNameLength = 60;

  static String? settingsValidationError(Map<String, Object?> settings) {
    final unknown = settings.keys.where((key) => !openKeys.contains(key));
    if (unknown.isNotEmpty) return 'Not a setting: ${unknown.join(', ')}';
    if (Overrides.fromJson(settings['overrides']).values.any(
      (set) => switch (set['name']) {
        final String name => name.trim().length > maxNameLength,
        _ => false,
      },
    )) {
      return 'That name is too long';
    }
    return null;
  }

  static const tvClient = 'tv';

  static const _libraryKeys = {'nodes', 'prefabs', 'overrides'};

  Map<String, Object?> get open {
    final file = toJson();
    final library = jsonObject(file['library']);
    return {
      for (final key in openKeys)
        key: _libraryKeys.contains(key) ? library[key] : launcherVariables[key],
    };
  }

  LauncherConfig patched(Map<String, Object?> settings) {
    final file = toJson();
    final client = jsonObject(jsonObject(file['clients'])[tvClient]);
    return LauncherConfig.fromJson({
      ...file,
      'clients': {
        tvClient: {
          ...client,
          'overrides': Overrides.fromJson(client['overrides'])
              .withValues(launcherNode, {
                for (final key in launcherVariables.keys)
                  if (settings.containsKey(key)) key: {'value': settings[key]},
              }, module: variablesModule.name),
        },
      },
      'library': {
        ...jsonObject(file['library']),
        for (final key in _libraryKeys)
          if (settings.containsKey(key)) key: settings[key],
      },
    }).copyWith(layout: layout, ownLayout: ownLayout);
  }

  LauncherConfig copyWith({
    Layout? layout,
    bool? ownLayout,
    Overrides? overrides,
    List<String>? wallpapers,
    int? wallpaperEvery,
    ToastOptions? toasts,
    List<Node>? nodes,
    List<Prefab>? prefabs,
    UpdateOptions? updates,
  }) => LauncherConfig(
    layout: layout ?? this.layout,
    ownLayout: ownLayout ?? (layout != null || this.ownLayout),
    overrides: overrides ?? this.overrides,
    wallpapers: wallpapers ?? this.wallpapers,
    wallpaperEvery: wallpaperEvery ?? this.wallpaperEvery,
    toasts: toasts ?? this.toasts,
    nodes: nodes ?? this.nodes,
    prefabs: prefabs ?? this.prefabs,
    updates: updates ?? this.updates,
  );

  factory LauncherConfig.fromJson(Json saved) =>
      LauncherConfig._current(_upToDate(saved));

  static Json _upToDate(Json saved) {
    try {
      return migrate(saved);
    } on FormatException catch (error) {
      if (isNewer(saved)) rethrow;
      _reportUnreadableLayout(error);
      return migrate(
        {...saved, 'v': versionOf(saved)}
          ..remove('layout')
          ..remove('clients'),
      );
    }
  }

  factory LauncherConfig._current(Json json) {
    final library = jsonObject(json['library']);
    final client = jsonObject(jsonObject(json['clients'])[tvClient]);
    final launcher = Overrides.fromJson(client['overrides'])
        .variableValues(launcherNode);
    return LauncherConfig(
      layout: _savedLayout(client),
      overrides: Overrides.fromJson(library['overrides']),
      wallpapers: switch (launcher['wallpapers']) {
        final List<Object?> paths =>
          paths.whereType<String>().take(maxWallpapers).toList(),
        _ => const [],
      },
      wallpaperEvery: switch (launcher['wallpaperEvery']) {
        final num minutes => minutes.toInt().clamp(0, maxWallpaperEvery),
        _ => 0,
      },
      toasts: switch (launcher['toasts']) {
        final Map<Object?, Object?> toasts => ToastOptions.fromJson(toasts),
        _ => const ToastOptions(),
      },
      nodes: userNodesFromJson(library['nodes']),
      prefabs: Prefab.listFromJson(library['prefabs']),
      updates: switch (launcher['updates']) {
        final Map<Object?, Object?> updates => UpdateOptions.fromJson(updates),
        _ => const UpdateOptions(),
      },
    );
  }

  static Layout? _savedLayout(Json client) {
    if (!client.containsKey('screens')) return null;
    try {
      return Layout.fromJson(client).normalised();
    } on FormatException catch (error) {
      _reportUnreadableLayout(error);
    }
    return null;
  }

  static void _reportUnreadableLayout(Object error) =>
      Zone.current.print('Saved layout unreadable, starting a new one: $error');

  Json toJson() => {
    'v': saveVersion,
    'app': appVersion,
    'library': {
      'nodes': [for (final node in nodes) node.toJson()],
      'prefabs': [for (final prefab in prefabs) prefab.toJson()],
      'overrides': overrides,
    },
    'clients': {
      tvClient: {
        'name': 'TV',
        if (ownLayout) ...layout.toJson()..remove('v'),
        if (_launcherOverrides.isNotEmpty) 'overrides': _launcherOverrides,
      },
    },
  };
}
