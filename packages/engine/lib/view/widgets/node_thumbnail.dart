import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/screens/screen_tree.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/view/widgets/picture.dart';

class NodeThumbnail extends StatelessWidget {
  const NodeThumbnail({super.key, required this.node, this.padding = 14});

  final Node node;

  final double padding;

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

class NodeArt extends ConsumerWidget {
  const NodeArt({super.key, required this.node});

  final String node;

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
    final pathOf = ref.watch(fileAddressProvider).value;
    if (file != null && pathOf != null) {
      return Image(
        image: pictureAt(pathOf(FileUse.picture, file)),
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
