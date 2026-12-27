import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_editor/controls/choice_box.dart';
import 'package:openlauncher_editor/controls/labelled_row.dart';
import 'package:openlauncher_editor/modules/module_edit_context.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';

List<Widget> appWidgetEditor(ModuleEdit edit) => [
  Consumer(
    builder: (context, ref, _) {
      final providers =
          ref.watch(hostPageProvider).value?.widgetProviders ?? const {};
      return LabelledRow(
        'Widget',
        ChoiceBox<String>(
          value: switch (edit.values['provider']) {
            final String id when providers.containsKey(id) => id,
            _ => null,
          },
          choices: providers,
          onChanged: (id) => edit.set('provider', id),
        ),
      );
    },
  ),
  const Text('Display only: the remote cannot select it.'),
  ...edit.fields(),
];
