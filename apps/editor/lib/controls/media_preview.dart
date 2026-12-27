import 'package:flutter/material.dart';
import 'package:openlauncher_engine/areas/wallpaper/wallpaper_state.dart';
import 'package:openlauncher_engine/view/widgets/picture.dart';

class MediaPreview extends StatelessWidget {
  const MediaPreview(this.url, {super.key});

  final String url;

  @override
  Widget build(BuildContext context) => switch (Wallpaper.fromPath(url)?.type) {
    WallpaperType.image => Image(
      image: ResizeImage(pictureAt(url), width: 640),
      fit: BoxFit.cover,
    ),
    WallpaperType.video => const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [Icon(Icons.movie_outlined, size: 32), Text('Video')],
      ),
    ),
    null => const Center(child: Icon(Icons.insert_drive_file_outlined)),
  };
}
