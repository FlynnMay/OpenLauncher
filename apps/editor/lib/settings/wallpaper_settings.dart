import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_editor/controls/busy.dart';
import 'package:openlauncher_editor/controls/choice_box.dart';
import 'package:openlauncher_editor/controls/file_pick.dart';
import 'package:openlauncher_editor/controls/image_carousel.dart';
import 'package:openlauncher_editor/controls/labelled_row.dart';
import 'package:openlauncher_editor/controls/media_preview.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';

class WallpaperSettings extends ConsumerStatefulWidget {
  const WallpaperSettings({super.key});

  static final turns = {
    for (final MapEntry(:key, :value) in wallpaperTurns.entries)
      int.parse(key): value,
  };

  @override
  ConsumerState<WallpaperSettings> createState() => _WallpaperSettingsState();
}

class _WallpaperSettingsState extends ConsumerState<WallpaperSettings>
    with Busy<WallpaperSettings> {
  @override
  Widget build(BuildContext context) {
    final api = ref.watch(hostClientProvider);
    final config = ref.watch(configProvider).value;
    final wallpapers = config?.wallpapers ?? const <String>[];
    final every = config?.wallpaperEvery ?? 0;
    Future<void> setWallpapers(List<String> paths) => whileBusy(
      () => setSettings(context, ref, {'wallpapers': List.unmodifiable(paths)}),
    );
    return Section('Wallpaper', [
      ImageCarousel(
        max: LauncherConfig.maxWallpapers,
        empty: 'A plain background',
        addLabel: 'Add a picture or video',
        firstLabel: every == 0
            ? 'Make this the wallpaper'
            : 'Show this one first',
        busy: busy,
        images: [
          for (final url in wallpapers)
            CarouselImage(id: url, child: MediaPreview(url)),
        ],
        onAdd: () => whileBusy(() async {
          final file = await pickFile(
            accept: 'image/*,video/mp4,video/webm,.mkv',
          );
          if (file == null) return;
          final url = await api.upload(file.send, wallpaper: true);
          if (!context.mounted) return;
          await setSettings(context, ref, {
            'wallpapers': [...wallpapers, url],
          });
        }),
        onRemove: (url) => setWallpapers([
          for (final other in wallpapers)
            if (other != url) other,
        ]),
        onFirst: (url) => setWallpapers([
          url,
          for (final other in wallpapers)
            if (other != url) other,
        ]),
      ),
      if (wallpapers.length > 1)
        LabelledRow(
          'Change',
          ChoiceBox<int>(
            value: WallpaperSettings.turns.containsKey(every) ? every : null,
            choices: WallpaperSettings.turns,
            onChanged: (minutes) => whileBusy(
              () => setSettings(context, ref, {
                'wallpaperEvery': minutes.clamp(
                  0,
                  LauncherConfig.maxWallpaperEvery,
                ),
              }),
            ),
          ),
        ),
    ]);
  }
}
