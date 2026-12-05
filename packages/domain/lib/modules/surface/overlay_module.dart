import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// Takes it off its parent's cells and draws it over the screen while its
/// `open` variable is set: docked to an edge or the middle, or placed by its
/// transform. Closed, it shows only its strip, if any.
class OverlayModule extends ModuleType {
  const OverlayModule()
    : super(
        'overlay',
        'Overlay',
        use: ModuleUse.onScreen,
        fields: const [...dockFields, ...behindFields],
        ownControls: const [
          Field('width', 'Width', FieldType.value, help: 'Pixels, or "fill".'),
          Field(
            'height',
            'Height',
            FieldType.value,
            help: 'Pixels, or "fill".',
          ),
        ],
      );

  static const maxBlur = 40;

  /// Where it docks and how it opens; these take one node at a time.
  static const dockFields = [
    Field(
      'dock',
      'Dock',
      FieldType.choice,
      unset: 'None',
      choices: {..._edges, 'middle': 'Middle'},
    ),
    // 0: at its edge with nothing showing; unset: not there.
    Field(
      'closed',
      'Collapsed size',
      FieldType.number,
      max: 400,
      step: 8,
      unset: 'Hidden',
      when: _atEdge,
    ),
    Field(
      'closeOnPress',
      'Close after a press',
      FieldType.toggle,
      defaultValue: false,
      when: _docked,
    ),
    Field(
      'opening',
      'Animation',
      FieldType.choice,
      defaultValue: 'expand',
      choices: {
        'expand': 'Expand',
        'slide': 'Slide',
        'fade': 'Fade',
        'instant': 'None',
      },
      when: _docked,
    ),
    Field(
      'reveal',
      'Content animation',
      FieldType.choice,
      defaultValue: 'always',
      choices: {
        'always': 'None',
        'fade': 'Fade',
        'late': 'Fade after opening',
        'slide': 'Slide',
      },
      when: _docked,
    ),
  ];

  /// What it does behind it; these take any number of nodes at once.
  static const behindFields = [
    // A percentage, as opacity is.
    Field('dim', 'Dim behind', FieldType.number, defaultValue: 0, step: 5),
    Field(
      'blur',
      'Blur behind',
      FieldType.number,
      defaultValue: 0,
      max: OverlayModule.maxBlur,
    ),
    // Back closes it, and the focus cannot leave it.
    Field('modal', 'Modal', FieldType.toggle, defaultValue: false),
  ];

  /// A docked size that fills the screen.
  static const fill = double.infinity;

  /// Largest docked size, in TV pixels.
  static const maxExtent = 960.0;

  /// The edges, or the middle.
  static const docks = ['left', 'right', 'top', 'bottom', 'middle'];
}

const overlayModule = OverlayModule();

extension NodeOverlay on Node {
  ModuleValues get _overlay => values(overlayModule.name) ?? const {};

  /// Drawn over the screen rather than on its parent's cells.
  bool get isOverlay => has(overlayModule.name);

  /// One of [OverlayModule.docks], or null for one placed by its transform.
  String? get dock => switch (_overlay['dock']) {
    final String at when OverlayModule.docks.contains(at) => at,
    _ => null,
  };

  bool get isDocked => dock != null;

  /// The screen edge it is docked to, if any.
  BarEdge? get edge => BarEdge.values.asNameMap()[dock];

  /// True for the left and right edges.
  bool get opensAcross => edge == BarEdge.left || edge == BarEdge.right;

  /// Open size in TV pixels, [OverlayModule.fill] for all of the screen; null
  /// for the dock's default.
  double? get dockWidth => _extent('width');
  double? get dockHeight => _extent('height');

  /// How much shows while closed; 0 leaves it at its edge with nothing
  /// showing. Null hides it: see [hiddenWhenClosed].
  double? get closed => _extent('closed');

  /// Whether it is not there while closed, and so cannot take the focus then.
  bool get hiddenWhenClosed => isDocked && closed == null;

  /// Whether a press on something in it closes it.
  bool get closeOnPress => isDocked && _overlay['closeOnPress'] == true;

  /// Defaults per dock: side bars are full height, top and bottom bars full
  /// width, one in the middle as tall as what is in it (null).
  double get openWidth =>
      dockWidth ??
      switch (edge) {
        BarEdge.left || BarEdge.right => 260,
        BarEdge.top || BarEdge.bottom => OverlayModule.fill,
        null => 595,
      };
  double? get openHeight =>
      dockHeight ??
      switch (edge) {
        BarEdge.left || BarEdge.right => OverlayModule.fill,
        BarEdge.top || BarEdge.bottom => 120,
        null => null,
      };

  /// 0 to 1.
  double get overlayDim => switch (_overlay['dim']) {
    final num dim => dim.clamp(0, 100) / 100,
    _ => 0,
  };

  double get overlayBlur => switch (_overlay['blur']) {
    final num blur => blur.clamp(0, OverlayModule.maxBlur).toDouble(),
    _ => 0,
  };

  bool get overlayModal => _overlay['modal'] == true;

  double? _extent(String key) => switch (_overlay[key]) {
    'fill' => OverlayModule.fill,
    final num size => size.toDouble(),
    _ => null,
  };
}

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

const _edges = {
  'left': 'Left edge',
  'right': 'Right edge',
  'top': 'Top edge',
  'bottom': 'Bottom edge',
};

bool _atEdge(Map<String, Object?> values) => _edges.containsKey(values['dock']);
bool _docked(Map<String, Object?> values) =>
    OverlayModule.docks.contains(values['dock']);
