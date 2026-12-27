import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_editor/controls/busy.dart';
import 'package:openlauncher_editor/controls/file_pick.dart';
import 'package:openlauncher_editor/controls/image_carousel.dart';
import 'package:openlauncher_editor/controls/media_preview.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_links/host_client.dart';

List<Widget> wallpaperEditor(ModuleEdit edit) => [
  _Files(edit: edit),
  if ((edit.shown.wallpaperFiles?.length ?? 0) > 1) ...edit.fields(),
];

class _Files extends ConsumerStatefulWidget {
  const _Files({required this.edit});

  final ModuleEdit edit;

  @override
  ConsumerState<_Files> createState() => _FilesState();
}

class _FilesState extends ConsumerState<_Files> with Busy<_Files> {
  @override
  Widget build(BuildContext context) {
    final api = ref.watch(hostClientProvider);
    final edit = widget.edit;
    final files = edit.shown.wallpaperFiles ?? const <String>[];
    void set(List<String> files) => edit.set('files', files);
    return ImageCarousel(
      max: LauncherConfig.maxWallpapers,
      empty: 'A plain background',
      addLabel: 'Add a picture or video',
      firstLabel: edit.shown.wallpaperEvery == 0
          ? 'Make this the wallpaper'
          : 'Show this one first',
      busy: busy,
      images: [
        for (final id in files)
          CarouselImage(id: id, child: MediaPreview(api.mediaUrl(id))),
      ],
      onAdd: () => whileBusy(() async {
        final file = await pickFile(
          accept: 'image/*,video/mp4,video/webm,.mkv',
        );
        if (file == null) return;
        final url = await api.upload(file.send, wallpaper: true);
        set([...files, HostClient.mediaIdOf(url)]);
      }),
      onRemove: (id) => set([
        for (final other in files)
          if (other != id) other,
      ]),
      onFirst: (id) => set([
        id,
        for (final other in files)
          if (other != id) other,
      ]),
    );
  }
}
