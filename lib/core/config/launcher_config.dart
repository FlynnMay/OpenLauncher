import 'package:flutter/foundation.dart';
import 'package:openlauncher_domain/json/json_read.dart';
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
    this.iconOverrides = const {},
    this.iconSources = const {},
    this.names = const {},
    this.wallpapers = const [],
    this.wallpaperEvery = 0,
    this.toasts = const ToastOptions(),
    this.nodes = const [],
    this.prefabs = const [],
    this.updates = const UpdateOptions(),
    this.packSettings = const {},
  }) : layout = layout ?? Layout.blank(),
       ownLayout = ownLayout ?? layout != null;

  final Layout layout;

  /// False while [layout] is a pack's starting layout, which is not saved.
  final bool ownLayout;

  /// Picture path by entity id, or by [Layout.pictureKey] for a node.
  final Map<String, String> iconOverrides;

  /// The entity whose picture to show, by entity id.
  final Map<String, String> iconSources;

  /// Custom name by entity id.
  final Map<String, String> names;

  final List<String> wallpapers;

  /// Minutes per wallpaper; 0 stays on the first.
  final int wallpaperEvery;

  static const maxWallpaperEvery = Duration.minutesPerDay * 7;
  static const maxWallpapers = 12;

  String? get wallpaper => wallpapers.firstOrNull;

  final ToastOptions toasts;
  final List<Node> nodes;
  final List<Prefab> prefabs;
  final UpdateOptions updates;

  /// Pack id -> setting key -> value, for the settings its `pack.json` asks
  /// for. Never a secret: those are kept apart.
  final Map<String, Map<String, Object?>> packSettings;

  /// Sent whole by `PUT /api/config`; [fileKeys] travel as file ids.
  static const openKeys = [
    'toasts',
    'updates',
    'nodes',
    'prefabs',
    'names',
    'iconSources',
    'wallpaperEvery',
    'packSettings',
    ...fileKeys,
  ];

  static const fileKeys = ['iconOverrides', 'wallpapers'];

  static const maxNameLength = 60;

  /// Why [settings] cannot be kept, or null.
  static String? settingsValidationError(Map<String, Object?> settings) {
    final unknown = settings.keys.where((key) => !openKeys.contains(key));
    if (unknown.isNotEmpty) return 'Not a setting: ${unknown.join(', ')}';
    if (settings['names'] case final Map<Object?, Object?> names
        when names.values.any(
          (name) => name is String && name.trim().length > maxNameLength,
        )) {
      return 'That name is too long';
    }
    return null;
  }

  /// The client whose screens these are.
  static const tvClient = 'tv';

  /// The settings that are the library's in the file.
  static const _libraryKeys = {'nodes', 'prefabs'};

  Map<String, Object?> get open {
    final file = toJson();
    final library = jsonObject(file['library']);
    return {
      for (final key in openKeys)
        key: _libraryKeys.contains(key) ? library[key] : file[key],
    };
  }

  LauncherConfig patched(Map<String, Object?> settings) {
    final file = toJson();
    return LauncherConfig.fromJson({
      ...file,
      for (final key in openKeys)
        if (settings.containsKey(key) && !_libraryKeys.contains(key))
          key: settings[key],
      'library': {
        ...jsonObject(file['library']),
        for (final key in _libraryKeys)
          if (settings.containsKey(key)) key: settings[key],
      },
    });
  }

  /// Giving a [layout] makes it the user's unless [ownLayout] says not.
  LauncherConfig copyWith({
    Layout? layout,
    bool? ownLayout,
    Map<String, String>? iconOverrides,
    Map<String, String>? iconSources,
    Map<String, String>? names,
    List<String>? wallpapers,
    int? wallpaperEvery,
    ToastOptions? toasts,
    List<Node>? nodes,
    List<Prefab>? prefabs,
    UpdateOptions? updates,
    Map<String, Map<String, Object?>>? packSettings,
  }) => LauncherConfig(
    layout: layout ?? this.layout,
    ownLayout: ownLayout ?? (layout != null || this.ownLayout),
    iconOverrides: iconOverrides ?? this.iconOverrides,
    iconSources: iconSources ?? this.iconSources,
    names: names ?? this.names,
    wallpapers: wallpapers ?? this.wallpapers,
    wallpaperEvery: wallpaperEvery ?? this.wallpaperEvery,
    toasts: toasts ?? this.toasts,
    nodes: nodes ?? this.nodes,
    prefabs: prefabs ?? this.prefabs,
    updates: updates ?? this.updates,
    packSettings: packSettings ?? this.packSettings,
  );

  /// Throws [FormatException] for a save from a newer release.
  factory LauncherConfig.fromJson(Json saved) =>
      LauncherConfig._current(_upToDate(saved));

  static Json _upToDate(Json saved) {
    try {
      return migrate(saved);
    } on FormatException catch (error) {
      if (isNewer(saved)) rethrow;
      _reportUnreadableLayout(error);
      return {...saved, 'v': saveVersion}
        ..remove('layout')
        ..remove('clients');
    }
  }

  factory LauncherConfig._current(Json json) {
    final library = jsonObject(json['library']);
    final client = jsonObject(jsonObject(json['clients'])[tvClient]);
    return LauncherConfig(
      layout: _savedLayout(client),
      iconOverrides: _strings(json['iconOverrides']),
      iconSources: _strings(json['iconSources']),
      names: _strings(json['names']),
      wallpapers: switch (json['wallpapers']) {
        final List<Object?> paths =>
          paths.whereType<String>().take(maxWallpapers).toList(),
        _ => const [],
      },
      wallpaperEvery: switch (json['wallpaperEvery']) {
        final num minutes => minutes.toInt().clamp(0, maxWallpaperEvery),
        _ => 0,
      },
      toasts: switch (json['toasts']) {
        final Map<Object?, Object?> toasts => ToastOptions.fromJson(toasts),
        _ => const ToastOptions(),
      },
      nodes: userNodesFromJson(library['nodes']),
      prefabs: Prefab.listFromJson(library['prefabs']),
      updates: switch (json['updates']) {
        final Map<Object?, Object?> updates => UpdateOptions.fromJson(updates),
        _ => const UpdateOptions(),
      },
      packSettings: _packSettings(json['packSettings']),
    );
  }

  /// Pack id -> its saved settings; anything that is not a map of plain
  /// values is left out.
  static Map<String, Map<String, Object?>> _packSettings(Object? json) {
    if (json is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String) key: _settingValues(value),
    };
  }

  /// One pack's setting key -> value, keeping only plain ones: see
  /// [_isPlain].
  static Map<String, Object?> _settingValues(Object? json) {
    if (json is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String && _isPlain(value)) key: value,
    };
  }

  /// Text, a number, a tick, or a list or map of these a few levels deep.
  static bool _isPlain(Object? value, [int depth = 0]) => switch (value) {
    String() || num() || bool() => true,
    final List<Object?> list =>
      depth < _deepest && list.every((one) => _isPlain(one, depth + 1)),
    final Map<Object?, Object?> map =>
      depth < _deepest &&
          map.entries.every(
            (entry) => entry.key is String && _isPlain(entry.value, depth + 1),
          ),
    _ => false,
  };

  /// How many lists and maps a setting's value may nest.
  static const _deepest = 4;

  static Map<String, String> _strings(Object? json) => {
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String && value is String) key: value,
  };

  /// The [client]'s screens; null while it has none of its own.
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
      debugPrint('Saved layout unreadable, starting a new one: $error');

  Json toJson() => {
    'v': saveVersion,
    'app': appVersion,
    'library': {
      'nodes': [for (final node in nodes) node.toJson()],
      'prefabs': [for (final prefab in prefabs) prefab.toJson()],
    },
    'clients': {
      tvClient: {'name': 'TV', if (ownLayout) ...layout.toJson()..remove('v')},
    },
    'iconOverrides': iconOverrides,
    'iconSources': iconSources,
    'names': names,
    'wallpapers': wallpapers,
    'wallpaperEvery': wallpaperEvery,
    'toasts': toasts.toJson(),
    'updates': updates.toJson(),
    if (packSettings.isNotEmpty) 'packSettings': packSettings,
  };
}
