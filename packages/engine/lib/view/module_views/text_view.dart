import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_engine/view/focus/focus_view.dart';
import 'package:openlauncher_engine/view/module_views/visual_look.dart';
import 'package:openlauncher_engine/view/widgets/marquee.dart';

class TextVisual extends ConsumerWidget {
  const TextVisual({super.key, required this.values, this.shrink = false});

  final Map<String, Object?> values;

  final bool shrink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = visualText(context, ref, values['text']);
    final look = visualStyle(context, ref, values);
    final size = BoxStyle.number(look['fontSize'], 1);
    final (align, alignment) = switch (look['textAlign']) {
      'left' => (TextAlign.left, Alignment.centerLeft),
      'right' => (TextAlign.right, Alignment.centerRight),
      _ => (TextAlign.center, Alignment.center),
    };
    final style = TextStyle(
      color: cssColour(
        look['color'],
        TileFocus.of(context) == false ? Colors.white60 : Colors.white,
      ),
      fontSize: size ?? 40,
      fontWeight: switch (look['fontWeight']) {
        'bold' => FontWeight.w600,
        'medium' => FontWeight.w500,
        _ => FontWeight.w300,
      },
      height: 1.15,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final overflow = values['overflow'] ?? 'fade';
    final speed = values['speed'];
    if (shrink) {
      return _atNaturalSize(
        text,
        style,
        align,
        alignment,
        overflow,
        speed is num ? speed.toDouble() : 40,
      );
    }
    if (text.isEmpty) return const SizedBox.expand();
    if (size == null) {
      return SizedBox.expand(
        child: FittedBox(
          alignment: alignment,
          child: Text(text, style: style, textAlign: align),
        ),
      );
    }
    return SizedBox.expand(
      child: switch (overflow) {
        'scroll' => Marquee(
          text: text.replaceAll('\n', ' '),
          style: style,
          alignment: alignment,
          speed: speed is num ? speed.toDouble() : 40,
        ),
        'wrap' => LayoutBuilder(
          builder: (context, box) => Align(
            alignment: alignment,
            child: _wrapped(text, style, align, _linesIn(box, style)),
          ),
        ),
        final overflow => Align(
          alignment: alignment,
          child: Text(
            text,
            style: style,
            textAlign: align,
            maxLines: 1,
            softWrap: false,
            overflow: switch (overflow) {
              'ellipsis' => TextOverflow.ellipsis,
              'clip' => TextOverflow.clip,
              _ => TextOverflow.fade,
            },
          ),
        ),
      },
    );
  }

  static Widget _wrapped(
    String text,
    TextStyle style,
    TextAlign align,
    int? lines,
  ) => Text(
    text,
    style: style,
    textAlign: align,
    maxLines: lines,
    overflow: lines == null ? TextOverflow.clip : TextOverflow.ellipsis,
  );

  static int? _linesIn(BoxConstraints box, TextStyle style) {
    if (!box.hasBoundedHeight) return null;
    return (box.maxHeight / (style.fontSize! * style.height!)).floor().clamp(
      1,
      100,
    );
  }

  Widget _atNaturalSize(
    String text,
    TextStyle style,
    TextAlign align,
    Alignment alignment,
    Object? overflow,
    double speed,
  ) => LayoutBuilder(
    builder: (context, box) {
      Widget oneLine(TextOverflow how) => Text(
        text,
        style: style,
        textAlign: align,
        maxLines: 1,
        softWrap: false,
        overflow: how,
      );
      return switch (overflow) {
        'ellipsis' => oneLine(TextOverflow.ellipsis),
        'clip' => oneLine(TextOverflow.clip),
        'wrap' => _wrapped(text, style, align, _linesIn(box, style)),
        'scroll' when box.hasBoundedWidth => SizedBox(
          height: style.fontSize! * style.height!,
          child: Marquee(
            text: text.replaceAll('\n', ' '),
            style: style,
            alignment: alignment,
            speed: speed,
          ),
        ),
        _ => oneLine(TextOverflow.fade),
      };
    },
  );
}
