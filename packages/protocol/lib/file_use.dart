enum FileUse {
  picture('custom-icons', 8 * 1024 * 1024, video: false),
  wallpaper('wallpaper', 300 * 1024 * 1024, video: true);

  const FileUse(this.folder, this.maxBytes, {required this.video});

  final String folder;
  final int maxBytes;
  final bool video;
}

typedef FileAddress = String Function(FileUse use, String id);
