import 'package:flutter/material.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/shared.dart';
import 'package:openlauncher_editor/controls/template_field.dart';
import 'package:openlauncher_editor/controls/tick_box.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';

class VisibilityFields extends StatelessWidget {
  const VisibilityFields({
    super.key,
    required this.visible,
    required this.keep,
    required this.onVisible,
    required this.onKeep,
    this.when = true,
    this.canKeep = true,
  });

  final Object? visible;
  final bool? keep;

  final void Function(Object visible) onVisible;
  final void Function(bool keep) onKeep;

  final bool when;

  final bool canKeep;

  @override
  Widget build(BuildContext context) {
    final shown = visible != false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TickBox(
          label: 'Visible',
          value: shown,
          onChanged: (shown) => onVisible(shown),
        ),
        if (shown && when)
          TemplateField(
            label: 'Visible when',
            value: visible is String ? visible! as String : '',
            onChanged: onVisible,
          ),
        if (canKeep)
          TickBox(
            label: 'Keep space when hidden',
            value: keep ?? false,
            onChanged: onKeep,
          ),
      ],
    );
  }
}

List<Widget> visibilityEditor(ModuleEdit edit) {
  final visible = [
    for (final node in edit.drawn) node.modules['visibility']?['visible'],
  ];
  return [
    VisibilityFields(
      visible: visible.toSet().length == 1 ? visible.first : null,
      when: edit.single,
      keep: shared(edit.drawn.map((node) => node.keep)),
      canKeep:
          edit.parents.isNotEmpty &&
          edit.parents.every((parent) => parent.mode != LayoutMode.free),
      onVisible: (visible) => edit.set(
        'visible',
        visible == true || visible == '' ? null : visible,
      ),
      onKeep: (keep) => edit.set('keep', keep ? true : null),
    ),
  ];
}
