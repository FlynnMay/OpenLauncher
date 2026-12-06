import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/media/media_dirs.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/features/home/picture.dart';

/// An entity's picture: artwork, line art, or its name.
class NodeThumbnail extends StatelessWidget {
  const NodeThumbnail({super.key, required this.node, this.padding = 14});

  final Node node;

  /// Padding around a square icon.
  final double padding;

  /// Whether [entity] is line art.
  static bool isBare(Node node) =>
      node.data[NodePicture.shape] == NodePicture.lineArt;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          node.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
    );
    final path = node.data[NodePicture.icon];
    if (path is! String) return fallback;
    if (isBare(node)) return svgPicture(path);
    final wide = node.data[NodePicture.shape] == NodePicture.banner;
    final image = Image(
      image: pictureAt(path),
      fit: wide ? BoxFit.cover : BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => fallback,
    );
    return wide
        ? image
        : Padding(padding: EdgeInsets.all(padding), child: image);
  }
}

/// A node's picture: the user's, else a preview of what is in it, else an
/// outline.
class NodeArt extends ConsumerWidget {
  const NodeArt({super.key, required this.node});

  final String node;

  /// How many entities the preview shows.
  static const _shown = 4;

  static const _outline =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 90" '
      'fill="none" stroke="#fff" stroke-width="4" stroke-linecap="round" '
      'stroke-linejoin="round">'
      '<path d="M46 30a5 5 0 0 1 5-5h18l8 9h32a5 5 0 0 1 5 5v26a5 5 0 0 1-5 '
      '5H51a5 5 0 0 1-5-5z"/></svg>';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(layoutViewProvider).value;
    final file = NodePicture.fileId(layout?.node(node)?.data[NodePicture.icon]);
    final pathOf = ref.watch(mediaPathProvider).value;
    if (file != null && pathOf != null) {
      return Image(
        image: pictureAt(pathOf(MediaUse.picture, file)),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => SvgPicture.string(_outline),
      );
    }
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final preview = [
      for (final item in layout?.node(node)?.contents ?? const <Node>[])
        ?nodes.byId(item.handed.firstOrNull),
    ].take(_shown).toList();
    if (preview.isEmpty) return SvgPicture.string(_outline);
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        spacing: 4,
        children: [
          for (var row = 0; row < 2; row++)
            Expanded(
              child: Row(
                spacing: 4,
                children: [
                  for (var i = row * 2; i < row * 2 + 2; i++)
                    Expanded(
                      child: i < preview.length
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: NodeThumbnail(
                                node: preview[i],
                                padding: 2,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
