import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/media/media_dirs.dart';
import 'package:openlauncher/core/screens/screens.dart';
import 'package:path/path.dart' as p;

enum WallpaperType { image, video }

@immutable
class Wallpaper {
  const Wallpaper(this.path, this.type);

  final String path;
  final WallpaperType type;

  /// Supported extensions by type. Animated GIF and WebP count as images.
  static const extensions = {
    'png': WallpaperType.image,
    'jpg': WallpaperType.image,
    'gif': WallpaperType.image,
    'webp': WallpaperType.image,
    'mp4': WallpaperType.video,
    'webm': WallpaperType.video,
    'mkv': WallpaperType.video,
  };

  static Wallpaper? fromPath(String? path) {
    if (path == null) return null;
    final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
    final type = extensions[extension];
    return type == null ? null : Wallpaper(path, type);
  }

  @override
  bool operator ==(Object other) =>
      other is Wallpaper && other.path == path && other.type == type;

  @override
  int get hashCode => Object.hash(path, type);
}

/// The shown screen's root, if it has its own Wallpaper.
final _ownProvider = Provider<Node?>((ref) {
  final root = ref.watch(currentScreenProvider)?.root;
  return root?.wallpaperFiles == null ? null : root;
});

/// Every wallpaper of the shown screen, in the user's order: its own, else
/// the launcher's.
final wallpapersProvider = Provider<List<Wallpaper>>((ref) {
  if (ref.watch(_ownProvider) case final root?) {
    final path = ref.watch(mediaPathProvider).value;
    if (path == null) return const [];
    return [
      for (final id in root.wallpaperFiles!)
        ?Wallpaper.fromPath(path(MediaUse.wallpaper, id)),
    ];
  }
  return [
    for (final path in ref.watch(configProvider).value?.wallpapers ?? const [])
      ?Wallpaper.fromPath(path),
  ];
});

/// Minutes per wallpaper; 0 for no rotation.
final wallpaperEveryProvider = Provider<int>(
  (ref) =>
      ref.watch(_ownProvider)?.wallpaperEvery ??
      ref.watch(configProvider).value?.wallpaperEvery ??
      0,
);

/// Counts rotations since first watched.
final _turnsProvider = StreamProvider.autoDispose.family<int, int>(
  (ref, minutes) =>
      Stream.periodic(Duration(minutes: minutes), (turn) => turn + 1),
);

/// The wallpaper to show now, or null.
final wallpaperProvider = Provider<Wallpaper?>((ref) {
  final all = ref.watch(wallpapersProvider);
  if (all.isEmpty) return null;
  final every = ref.watch(wallpaperEveryProvider);
  if (every <= 0 || all.length < 2) return all.first;
  return all[(ref.watch(_turnsProvider(every)).value ?? 0) % all.length];
});
