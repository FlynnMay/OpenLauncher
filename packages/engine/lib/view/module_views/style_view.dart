import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_domain/style/style.dart';

({Color? color, Gradient? gradient}) styleFill(BoxStyle style) {
  final colors = [for (final color in style.colors) Color(color)];
  if (colors.length < 2) return (color: colors.firstOrNull, gradient: null);
  final radians = style.angle * pi / 180;
  final towards = Alignment(sin(radians), -cos(radians));
  return (
    color: null,
    gradient: LinearGradient(
      begin: -towards,
      end: towards,
      colors: colors,
      stops: style.positions,
    ),
  );
}

BorderRadius styleShape(BoxStyle style, double fallback) =>
    switch (style.corners) {
      [final topLeft, final topRight, final bottomRight, final bottomLeft] =>
        BorderRadius.only(
          topLeft: Radius.circular(topLeft),
          topRight: Radius.circular(topRight),
          bottomRight: Radius.circular(bottomRight),
          bottomLeft: Radius.circular(bottomLeft),
        ),
      _ => BorderRadius.circular(fallback),
    };

List<BoxShadow>? styleShadow(BoxStyle style) => style.shadow == 0
    ? null
    : [
        BoxShadow(
          color: Colors.black54,
          blurRadius: style.shadow,
          offset: Offset(0, style.shadow / 3),
        ),
      ];

Widget styleOpacity(BoxStyle style, Widget child) =>
    style.opacity == 1 ? child : Opacity(opacity: style.opacity, child: child);

class StyleScope extends InheritedWidget {
  const StyleScope({super.key, required this.values, required super.child});

  final Style values;

  static Style of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StyleScope>()?.values ??
      const {};

  static Widget under(BuildContext context, Style style, Widget child) {
    final own = inheritedOf(style);
    return own.isEmpty
        ? child
        : StyleScope(values: {...of(context), ...own}, child: child);
  }

  @override
  bool updateShouldNotify(StyleScope oldWidget) =>
      !mapEquals(values, oldWidget.values);
}

const defaultCorner = 10.0;

double paddingOf(BoxStyle box) => box.padding ?? (box.isEmpty ? 0 : 8);

const overhang = 12.0;

class Inflated extends CustomClipper<Rect> {
  const Inflated(this.by);

  final double by;

  @override
  Rect getClip(Size size) => (Offset.zero & size).inflate(by);

  @override
  bool shouldReclip(Inflated oldClipper) => oldClipper.by != by;
}

class NodeBox extends StatelessWidget {
  const NodeBox({super.key, required this.box, required this.child});

  final BoxStyle box;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (box.isEmpty) {
      return box.clip
          ? ClipRect(clipper: const Inflated(overhang), child: child)
          : child;
    }
    final fill = styleFill(box);
    final shape = styleShape(box, defaultCorner);
    final border = box.border;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill.color,
        gradient: fill.gradient,
        borderRadius: shape,
        boxShadow: styleShadow(box),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: border == null
              ? null
              : Border.all(color: Color(border), width: box.borderWidth),
        ),
        child: box.clip ? ClipRRect(borderRadius: shape, child: child) : child,
      ),
    );
  }
}
