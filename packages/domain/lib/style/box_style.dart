import 'package:meta/meta.dart';
import 'package:openlauncher_domain/style/style.dart';

@immutable
class BoxStyle {
  const BoxStyle({
    this.colors = const [],
    this.stops = const [],
    this.angle = 180,
    this.border,
    this.borderWidth = 2,
    this.corners,
    this.padding,
    this.clip = false,
    this.opacity = 1,
    this.shadow = 0,
  });

  static const none = BoxStyle();
  static const maxColors = 8;

  final List<int> colors;

  final List<double> stops;

  List<double> get positions => stops.length == colors.length
      ? stops
      : [
          for (var i = 0; i < colors.length; i++)
            colors.length < 2 ? 0 : i / (colors.length - 1),
        ];

  final int angle;

  final int? border;
  final double borderWidth;

  final List<double>? corners;

  final double? padding;

  final bool clip;

  final double opacity;

  final double shadow;

  bool get isEmpty => colors.isEmpty && border == null && shadow == 0;

  static int? parseColor(Object? css) {
    if (css is! String ||
        !RegExp(r'^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(css)) {
      return null;
    }
    final rgb = int.parse(css.substring(1, 7), radix: 16);
    final alpha = css.length == 9
        ? int.parse(css.substring(7), radix: 16)
        : 255;
    return alpha << 24 | rgb;
  }

  static String colorToCss(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}'
      '${(argb >>> 24).toRadixString(16).padLeft(2, '0')}';

  static double? number(Object? value, [num low = 0, num high = 1000]) {
    final number = switch (value) {
      final num number => number.toDouble(),
      final String text => double.tryParse(text.trim()),
      _ => null,
    };
    return number == null || !number.isFinite
        ? null
        : number.clamp(low, high).toDouble();
  }

  factory BoxStyle.of(Style style) {
    final background = style['background'];
    final colors = background is Map ? background['colors'] : null;
    final stops = background is Map ? background['stops'] : null;
    final angle = background is Map ? background['angle'] : null;
    final read = [
      ?parseColor(background),
      if (colors is List)
        for (final color in colors.take(maxColors)) ?parseColor(color),
    ];
    var last = 0.0;
    final fits =
        stops is List &&
        read.length > 1 &&
        stops.length == read.length &&
        (colors as List).length == read.length &&
        stops.every((stop) {
          if (stop is! num || !(stop >= last && stop <= 1)) return false;
          last = stop * 1.0;
          return true;
        });
    return BoxStyle(
      colors: read,
      stops: fits ? [for (final stop in stops) (stop as num) * 1.0] : const [],
      angle: angle is num && angle.isFinite ? angle.round() % 360 : 180,
      border: parseColor(style['borderColor']),
      borderWidth: number(style['borderWidth'], 0, 20) ?? 2,
      corners: switch (style['radius']) {
        final List<Object?> each when each.length == 4 => [
          for (final corner in each) number(corner, 0, 120) ?? 0,
        ],
        final all => switch (number(all, 0, 120)) {
          null => null,
          final all => List.filled(4, all),
        },
      },
      padding: number(style['padding'], 0, 80),
      clip: style['clip'] == true,
      opacity: (number(style['opacity'], 0, 100) ?? 100) / 100,
      shadow: number(style['shadow'], 0, 60) ?? 0,
    );
  }

  static Object? backgroundOf(
    List<int> colors, [
    List<double> stops = const [],
    int angle = 180,
  ]) => switch (colors) {
    [] => null,
    [final only] => colorToCss(only),
    _ => {
      'colors': colors.map(colorToCss).toList(),
      if (stops.length == colors.length) 'stops': stops,
      'angle': angle,
    },
  };
}
