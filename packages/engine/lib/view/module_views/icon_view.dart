import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/view/module_views/visual_look.dart';
import 'package:openlauncher_engine/view/widgets/pack_icon.dart';

class IconVisual extends ConsumerWidget {
  const IconVisual({super.key, required this.values});

  final Map<String, Object?> values;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final icon = visualText(context, ref, values['icon']).trim();
    final size = values['size'];
    final colour = cssColour(visualStyle(context, ref, values)['color']);
    return size is num
        ? PackIcon(icon, color: colour, size: size.toDouble())
        : FittedBox(child: PackIcon(icon, color: colour));
  }
}
