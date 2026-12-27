import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/features/home/node_thumbnail.dart';
import 'package:openlauncher/features/modules/visual_look.dart';

class PreviewVisual extends ConsumerWidget {
  const PreviewVisual({super.key, required this.values});

  final Map<String, Object?> values;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      NodeArt(node: visualText(context, ref, values['node']).trim());
}
