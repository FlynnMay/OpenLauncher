import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

const wallpaperTurns = {
  '0': 'Stay on the first',
  '1': 'Every minute',
  '5': 'Every 5 minutes',
  '15': 'Every 15 minutes',
  '30': 'Every half hour',
  '60': 'Every hour',
  '180': 'Every 3 hours',
  '1440': 'Every day',
};

class WallpaperModule extends ModuleType {
  const WallpaperModule()
    : super(
        'wallpaper',
        'Wallpaper',
        use: ModuleUse.screenRoot,
        fields: const [
          Field(
            'every',
            'Change',
            FieldType.choice,
            defaultValue: '0',
            choices: wallpaperTurns,
          ),
        ],
      );
}

const wallpaperModule = WallpaperModule();

extension NodeWallpaper on Node {
  List<String>? get wallpaperFiles => switch (values(wallpaperModule.name)) {
    null => null,
    final values => [
      if (values['files'] case final List<Object?> files)
        ...files.whereType<String>(),
    ],
  };

  int get wallpaperEvery => switch (values(wallpaperModule.name)?['every']) {
    final num minutes => minutes.toInt(),
    final String minutes => int.tryParse(minutes) ?? 0,
    _ => 0,
  };
}
