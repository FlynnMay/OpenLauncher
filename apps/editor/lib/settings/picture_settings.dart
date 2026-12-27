import 'package:flutter/material.dart';
import 'package:openlauncher_editor/controls/busy.dart';
import 'package:openlauncher_editor/controls/file_pick.dart';
import 'package:openlauncher_editor/controls/image_carousel.dart';

class PictureSettings extends StatefulWidget {
  const PictureSettings({
    super.key,
    required this.picture,
    required this.onPicked,
    this.onCleared,
    this.empty = 'No picture',
    this.clearLabel = 'Remove',
    this.aspectRatio = 16 / 9,
  });

  final Widget? picture;

  final Future<void> Function(PickedFile file) onPicked;

  final Future<void> Function()? onCleared;
  final String empty, clearLabel;
  final double aspectRatio;

  @override
  State<PictureSettings> createState() => _PictureSettingsState();
}

class _PictureSettingsState extends State<PictureSettings>
    with Busy<PictureSettings> {
  @override
  Widget build(BuildContext context) => ImageCarousel(
    images: [
      if (widget.picture case final picture?)
        CarouselImage(id: 'picture', child: picture),
    ],
    aspectRatio: widget.aspectRatio,
    empty: widget.empty,
    addLabel: 'Choose a picture',
    replaceLabel: 'Choose a picture',
    removeLabel: widget.clearLabel,
    busy: busy,
    onAdd: () => whileBusy(() async {
      final file = await pickFile(accept: 'image/*');
      if (file != null) await widget.onPicked(file);
    }),
    onRemove: switch (widget.onCleared) {
      null => null,
      final clear => (_) => whileBusy(clear),
    },
  );
}
