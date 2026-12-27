import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';

bool _inLine(Map<String, Object?> values) =>
    values['mode'] == 'row' || values['mode'] == 'column';
bool _onCells(Map<String, Object?> values) => !_inLine(values);

class LayoutModule extends ModuleType {
  const LayoutModule()
    : super(
        'layout',
        'Layout',
        fields: const [
          Field(
            'mode',
            'Layout',
            FieldType.choice,
            defaultValue: 'flow',
            choices: {
              'flow': 'Flow',
              'grid': 'Grid',
              'row': 'Row',
              'column': 'Column',
            },
          ),
          Field(
            'columns',
            'Columns',
            FieldType.number,
            defaultValue: defaultColumns,
            min: 1,
            max: maxColumns,
            when: _onCells,
          ),
          Field(
            'rowHeight',
            'Row height',
            FieldType.number,
            min: 16,
            max: 400,
            step: 4,
            unset: 'Auto',
            when: _onCells,
          ),
          Field(
            'spacing',
            'Spacing',
            FieldType.number,
            max: 80,
            step: 2,
            unset: 'Default',
            when: _onCells,
          ),
          Field(
            'gap',
            'Gap',
            FieldType.number,
            max: 80,
            step: 2,
            defaultValue: 0,
            when: _inLine,
          ),
          Field('fit', 'Stretch to fit', FieldType.toggle, when: _inLine),
          Field(
            'align',
            'Align',
            FieldType.choice,
            unset: 'Default',
            choices: {
              'start': 'Start',
              'center': 'Centre',
              'end': 'End',
              'stretch': 'Stretch',
            },
            when: _inLine,
          ),
          Field(
            'itemW',
            'Item width (cells)',
            FieldType.number,
            min: 1,
            max: maxColumns,
            unset: 'Each its own',
            when: _onCells,
          ),
          Field(
            'itemH',
            'Item height (cells)',
            FieldType.number,
            min: 1,
            max: 60,
            unset: 'Each its own',
            when: _onCells,
          ),
        ],
      );

  static const defaultColumns = 5;

  static const minRowHeight = 16.0, maxRowHeight = 400.0;

  static const barRowHeight = 36.0;

  static const defaultSpacingX = 20.0, defaultSpacingY = 16.0;
  static const maxSpacing = 80.0;

  static const globalColumns = 12;
  static const maxColumns = 24;

  static const maxReach = 999;
}

const layoutModule = LayoutModule();

extension NodeLayout on Node {
  ModuleValues get _layout => values(layoutModule.name) ?? const {};

  double? _measure(String key) => switch (_layout[key]) {
    final num measure => measure.toDouble(),
    _ => null,
  };

  LayoutMode get mode => !has(layoutModule.name)
      ? LayoutMode.free
      : LayoutMode.values.asNameMap()[_layout['mode']] ?? LayoutMode.flow;

  int get columns => switch (_layout['columns']) {
    final num columns => columns.toInt(),
    _ => LayoutModule.defaultColumns,
  };

  double? get spacing => _measure('spacing');
  double get spacingX => spacing ?? LayoutModule.defaultSpacingX;
  double get spacingY => spacing ?? LayoutModule.defaultSpacingY;

  double? get rowHeight => _measure('rowHeight');

  double? get itemW => _measure('itemW');
  double? get itemH => _measure('itemH');

  double get gap => _measure('gap') ?? 0;

  bool get fit => _layout['fit'] == true;

  String? get align => switch (_layout['align']) {
    final String align => align,
    _ => null,
  };
}
