import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum MediaUse {
  picture('custom-icons', 8 * 1024 * 1024, video: false),
  wallpaper('wallpaper', 300 * 1024 * 1024, video: true);

  const MediaUse(this.folder, this.maxBytes, {required this.video});

  final String folder;
  final int maxBytes;
  final bool video;
}

final mediaDirProvider = FutureProvider.family<Directory, MediaUse>((
  ref,
  use,
) async {
  final support = await getApplicationSupportDirectory();
  return Directory(p.join(support.path, use.folder));
});

typedef MediaPath = String Function(MediaUse use, String id);

final mediaPathProvider = FutureProvider<MediaPath>((ref) async {
  final dirs = {
    for (final use in MediaUse.values)
      use: await ref.watch(mediaDirProvider(use).future),
  };
  return (use, id) => p.join(dirs[use]!.path, id);
});
