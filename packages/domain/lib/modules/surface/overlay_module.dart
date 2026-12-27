import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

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

  static const dockFields = [
    Field(
      'dock',
      'Dock',
      FieldType.choice,
      unset: 'None',
      choices: {..._edges, 'middle': 'Middle'},
    ),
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

  static const behindFields = [
    Field('dim', 'Dim behind', FieldType.number, defaultValue: 0, step: 5),
    Field(
      'blur',
      'Blur behind',
      FieldType.number,
      defaultValue: 0,
      max: OverlayModule.maxBlur,
    ),
    Field('modal', 'Modal', FieldType.toggle, defaultValue: false),
  ];

  static const fill = double.infinity;

  static const maxExtent = 960.0;

  static const docks = ['left', 'right', 'top', 'bottom', 'middle'];
}

const overlayModule = OverlayModule();

extension NodeOverlay on Node {
  ModuleValues get _overlay => values(overlayModule.name) ?? const {};

  bool get isOverlay => has(overlayModule.name);

  String? get dock => switch (_overlay['dock']) {
    final String at when OverlayModule.docks.contains(at) => at,
    _ => null,
  };

  bool get isDocked => dock != null;

  BarEdge? get edge => BarEdge.values.asNameMap()[dock];

  bool get opensAcross => edge == BarEdge.left || edge == BarEdge.right;

  double? get dockWidth => _extent('width');
  double? get dockHeight => _extent('height');

  double? get closed => _extent('closed');

  bool get hiddenWhenClosed => isDocked && closed == null;

  bool get closeOnPress => isDocked && _overlay['closeOnPress'] == true;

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

const _edges = {
  'left': 'Left edge',
  'right': 'Right edge',
  'top': 'Top edge',
  'bottom': 'Bottom edge',
};

bool _atEdge(Map<String, Object?> values) => _edges.containsKey(values['dock']);
bool _docked(Map<String, Object?> values) =>
    OverlayModule.docks.contains(values['dock']);
