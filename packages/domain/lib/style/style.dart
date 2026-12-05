import 'package:openlauncher_domain/fields/field.dart';

/// A component's saved style: property name -> value.
typedef Style = Map<String, Object?>;

/// One style property, described as data for the editor.
class StyleProp extends Field {
  const StyleProp(
    super.key,
    super.label,
    super.type, {
    this.inherits = false,
    super.defaultValue,
    super.choices,
    super.min,
    super.max,
    super.step,
    super.unset = 'Default',
  });

  /// Whether children inherit it unless they set their own.
  final bool inherits;
}

/// Every style property. A new one goes here, in the key list of whatever
/// takes it, and where it is drawn.
const styleProps = [
  StyleProp('background', 'Background', FieldType.fill),
  StyleProp('borderColor', 'Border colour', FieldType.colour),
  StyleProp(
    'borderWidth',
    'Border width',
    FieldType.number,
    defaultValue: 2,
    max: 20,
    unset: null,
  ),
  StyleProp('radius', 'Corners', FieldType.corners, max: 120, step: 2),
  StyleProp('padding', 'Padding', FieldType.number, max: 80, step: 2),
  StyleProp(
    'clip',
    'Clip contents',
    FieldType.toggle,
    defaultValue: false,
    unset: null,
  ),
  StyleProp(
    'opacity',
    'Opacity %',
    FieldType.number,
    defaultValue: 100,
    max: 100,
    step: 5,
    unset: null,
  ),
  StyleProp(
    'shadow',
    'Shadow',
    FieldType.number,
    defaultValue: 0,
    max: 60,
    step: 2,
    unset: null,
  ),
  StyleProp('color', 'Colour', FieldType.colour, inherits: true),
  StyleProp(
    'fontSize',
    'Font size',
    FieldType.number,
    inherits: true,
    min: 8,
    max: 200,
    step: 2,
  ),
  StyleProp(
    'fontWeight',
    'Font weight',
    FieldType.choice,
    inherits: true,
    choices: {'light': 'Light', 'medium': 'Medium', 'bold': 'Bold'},
  ),
  StyleProp(
    'textAlign',
    'Text align',
    FieldType.choice,
    inherits: true,
    choices: {'left': 'Left', 'center': 'Centre', 'right': 'Right'},
  ),
  // A container's scroll bar. Read by `ScrollbarStyle.of`.
  StyleProp(
    'scrollbarSide',
    'Position',
    FieldType.choice,
    defaultValue: 'end',
    choices: {'end': 'Right / bottom', 'start': 'Left / top'},
    unset: null,
  ),
  StyleProp(
    'scrollbarSize',
    'Thickness',
    FieldType.number,
    defaultValue: 6,
    min: 1,
    max: 40,
    unset: null,
  ),
  StyleProp(
    'scrollbarLength',
    'Length %',
    FieldType.number,
    defaultValue: 100,
    min: 5,
    max: 100,
    step: 5,
    unset: null,
  ),
  StyleProp(
    'scrollbarMargin',
    'Edge margin',
    FieldType.number,
    defaultValue: 4,
    max: 80,
    unset: null,
  ),
  StyleProp(
    'scrollbarEndMargin',
    'End margin',
    FieldType.number,
    defaultValue: 4,
    max: 200,
    step: 2,
    unset: null,
  ),
  StyleProp(
    'scrollbarOpacity',
    'Opacity %',
    FieldType.number,
    defaultValue: 100,
    max: 100,
    step: 5,
    unset: null,
  ),
  StyleProp('scrollbarThumb', 'Thumb', FieldType.fill),
  StyleProp('scrollbarThumbBorder', 'Thumb border colour', FieldType.colour),
  StyleProp(
    'scrollbarThumbBorderWidth',
    'Thumb border width',
    FieldType.number,
    defaultValue: 1,
    max: 20,
    unset: null,
  ),
  StyleProp(
    'scrollbarThumbRadius',
    'Thumb corners',
    FieldType.number,
    max: 120,
    unset: 'Round',
  ),
  StyleProp(
    'scrollbarInset',
    'Thumb inset',
    FieldType.number,
    defaultValue: 0,
    max: 20,
    unset: null,
  ),
  StyleProp(
    'scrollbarMinLength',
    'Thumb minimum length',
    FieldType.number,
    defaultValue: 24,
    min: 4,
    max: 400,
    step: 4,
    unset: null,
  ),
  StyleProp('scrollbarTrack', 'Track', FieldType.fill),
  StyleProp('scrollbarTrackBorder', 'Track border colour', FieldType.colour),
  StyleProp(
    'scrollbarTrackBorderWidth',
    'Track border width',
    FieldType.number,
    defaultValue: 1,
    max: 20,
    unset: null,
  ),
  StyleProp(
    'scrollbarTrackRadius',
    'Track corners',
    FieldType.number,
    max: 120,
    unset: 'Round',
  ),
];

/// Properties of any box.
const boxStyle = [
  'background',
  'borderColor',
  'borderWidth',
  'radius',
  'padding',
  'clip',
  'opacity',
  'shadow',
];

/// Properties of a container's scroll bar.
const scrollbarStyle = [
  'scrollbarSide',
  'scrollbarSize',
  'scrollbarLength',
  'scrollbarMargin',
  'scrollbarEndMargin',
  'scrollbarOpacity',
  'scrollbarThumb',
  'scrollbarThumbBorder',
  'scrollbarThumbBorderWidth',
  'scrollbarThumbRadius',
  'scrollbarInset',
  'scrollbarMinLength',
  'scrollbarTrack',
  'scrollbarTrackBorder',
  'scrollbarTrackBorderWidth',
  'scrollbarTrackRadius',
];

/// Text properties; containers pass these down.
const textStyle = ['color', 'fontSize', 'fontWeight', 'textAlign'];

/// The properties named [keys], in declaration order.
List<StyleProp> stylePropsOf(Iterable<String> keys) => [
  for (final prop in styleProps)
    if (keys.contains(prop.key)) prop,
];

/// Never throws; anything unreadable is an empty style.
Style styleFromJson(Object? json) => switch (json) {
  final Map<Object?, Object?> style => {
    for (final MapEntry(:key, :value) in style.entries)
      if (key is String && value != null) key: value,
  },
  _ => const {},
};

/// Merges [values] over [style]; null removes a property.
Style withStyle(Style style, Style values) =>
    {...style, ...values}..removeWhere((_, value) => value == null);

/// The inherited properties of [style].
Style inheritedOf(Style style) => {
  for (final prop in styleProps)
    if (prop.inherits && style[prop.key] != null) prop.key: style[prop.key],
};
