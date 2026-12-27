import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_editor/controls/choice_box.dart';
import 'package:openlauncher_editor/controls/labelled_row.dart';
import 'package:openlauncher_editor/controls/number_field.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/selection.dart';

String barName(String dock) => switch (dock) {
  'left' => 'Left',
  'right' => 'Right',
  'top' => 'Top',
  'bottom' => 'Bottom',
  'middle' => 'Middle',
  _ => dock,
};

class ExtentBox extends StatelessWidget {
  const ExtentBox({
    super.key,
    required this.label,
    required this.value,
    required this.defaultValue,
    required this.onChanged,
  });

  final String label;

  final double? value;

  final double? defaultValue;
  final void Function(double? value) onChanged;

  static const _auto = 'auto', _fill = 'fill', _fixed = 'fixed';

  @override
  Widget build(BuildContext context) {
    final value = this.value, byDefault = defaultValue;
    final numbered = value != null && value != OverlayModule.fill;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabelledRow(
          label,
          ChoiceBox<String>(
            value: value == null
                ? _auto
                : numbered
                ? _fixed
                : _fill,
            choices: {
              _auto: switch (byDefault) {
                null => 'Auto (fit content)',
                OverlayModule.fill => 'Auto (fill)',
                _ => 'Auto (${byDefault.round()})',
              },
              _fill: 'Fill',
              _fixed: 'Fixed',
            },
            onChanged: (choice) => onChanged(switch (choice) {
              _fill => OverlayModule.fill,
              _fixed =>
                byDefault == null || byDefault == OverlayModule.fill
                    ? 300
                    : byDefault,
              _ => null,
            }),
          ),
        ),
        if (numbered)
          NumberField(
            label: '',
            value: value,
            min: 40,
            max: OverlayModule.maxExtent.round(),
            step: 10,
            onChanged: (size) => onChanged(size * 1.0),
          ),
      ],
    );
  }
}

List<Widget> dockFields(
  Node container,
  void Function(Node Function(Node container) how) change,
) {
  final defaults = Node.layout(id: '', overlay: {'dock': ?container.dock});
  final values = container.values(overlayModule.name) ?? const {};
  final [dock, ...rest] = [
    for (final field in OverlayModule.dockFields)
      if (field.when?.call(values) ?? true) field,
  ];
  List<Widget> fields(List<Field> options) => ruleFields(
    options: options,
    json: values,
    onChanged: (key, value) => change(
      (container) => withRule(container, overlayModule.name, key, value),
    ),
  );
  return [
    ...fields([dock]),
    if (container.isDocked) ...[
      ExtentBox(
        label: 'Width',
        value: container.dockWidth,
        defaultValue: defaults.openWidth,
        onChanged: (width) => change(
          (container) =>
              withRule(container, overlayModule.name, 'width', width),
        ),
      ),
      ExtentBox(
        label: 'Height',
        value: container.dockHeight,
        defaultValue: defaults.openHeight,
        onChanged: (height) => change(
          (container) =>
              withRule(container, overlayModule.name, 'height', height),
        ),
      ),
    ],
    ...fields(rest),
    if (container.isDocked) const _Replay(),
  ];
}

class _Replay extends ConsumerWidget {
  const _Replay();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: ref.watch(barReplayProvider)
          ? null
          : () => ref.read(barReplayProvider.notifier).play(),
      icon: const Icon(Icons.play_arrow),
      label: const Text('Preview animation'),
    ),
  );
}
