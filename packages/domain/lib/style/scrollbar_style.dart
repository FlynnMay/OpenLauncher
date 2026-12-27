import 'package:meta/meta.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_domain/style/style.dart';

@immutable
class ScrollbarStyle {
  const ScrollbarStyle({
    this.thumb = BoxStyle.none,
    this.track = BoxStyle.none,
    this.start = false,
    this.size = 6,
    this.length = 1,
    this.margin = 4,
    this.endMargin = 4,
    this.inset = 0,
    this.minLength = 24,
    this.opacity = 1,
  });

  final BoxStyle thumb;

  final BoxStyle track;

  final bool start;

  final double size;

  final double length;

  final double margin, endMargin;

  final double inset;

  final double minLength;

  final double opacity;

  factory ScrollbarStyle.of(Style style) {
    BoxStyle part(String name) => BoxStyle.of({
      'background': style[name],
      'borderColor': style['${name}Border'],
      'borderWidth': style['${name}BorderWidth'] ?? 1,
      'radius': style['${name}Radius'],
    });
    final size = BoxStyle.number(style['scrollbarSize'], 1, 40) ?? 6;
    return ScrollbarStyle(
      thumb: part('scrollbarThumb'),
      track: part('scrollbarTrack'),
      start: style['scrollbarSide'] == 'start',
      size: size,
      length: (BoxStyle.number(style['scrollbarLength'], 5, 100) ?? 100) / 100,
      margin: BoxStyle.number(style['scrollbarMargin'], 0, 80) ?? 4,
      endMargin: BoxStyle.number(style['scrollbarEndMargin'], 0, 200) ?? 4,
      inset: (BoxStyle.number(style['scrollbarInset'], 0, 20) ?? 0).clamp(
        0,
        (size - 1) / 2,
      ),
      minLength: BoxStyle.number(style['scrollbarMinLength'], 4, 400) ?? 24,
      opacity:
          (BoxStyle.number(style['scrollbarOpacity'], 0, 100) ?? 100) / 100,
    );
  }
}
