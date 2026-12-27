import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_editor/controls/dialogs.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/modules/module_sections.dart';
import 'package:openlauncher_editor/settings/access_note.dart';
import 'package:openlauncher_editor/settings/devices_settings.dart';
import 'package:openlauncher_editor/settings/prefab_settings.dart';
import 'package:openlauncher_editor/settings/update_settings.dart';
import 'package:openlauncher_editor/settings/values_settings.dart';
import 'package:openlauncher_editor/settings/wallpaper_settings.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';

class GlobalProperties extends ConsumerWidget {
  const GlobalProperties({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider).value;
    if (config == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WallpaperSettings(),
        if (config.ownLayout) const _RevertLayout(),
        SwitchListTile(
          dense: true,
          title: const Text('Remember the last screen'),
          subtitle: const Text('Otherwise it starts on the startup screen'),
          value: config.layout.startup.remember,
          onChanged: (remember) => runLauncher(
            context,
            ref,
            'launcher://screen/startup',
            {'remember': remember},
          ),
        ),
        ValuesSettings(
          nodes: config.nodes,
          onNodes: (nodes) =>
              changeSettings(context, ref, (c) => c.copyWith(nodes: nodes)),
        ),
        const PrefabList(),
        Section('Notifications', open: false, [
          const AccessNote(Access.notifications),
          ...optionFields(
            options: ToastOptions.options,
            values: config.toasts.toJson(),
            onChanged: (toasts) =>
                setSettings(context, ref, {'toasts': toasts}),
          ),
        ]),
        const UpdateSettings(),
        const DevicesSettings(),
      ],
    );
  }
}

class ScreenProperties extends ConsumerWidget {
  const ScreenProperties({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final screen = ref.watch(editedLayoutProvider)?.start;
    if (screen == null) return const SizedBox.shrink();
    final startup = ref.watch(
      configProvider.select((config) => config.value?.layout.startup),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          dense: true,
          title: const Text('Startup screen'),
          value: startup?.screen == screen.id,
          onChanged: (on) => on
              ? runLauncher(context, ref, 'launcher://screen/startup', {
                  'id': screen.id,
                  'remember': startup?.remember ?? false,
                })
              : null,
        ),
        ModuleSections(
          nodes: [screen.root],
          parents: const [],
          changeEach: (how) => editNodes(context, ref, [screen.root.id], how),
          changeDocument: (how) => editDocument(context, ref, how),
        ),
      ],
    );
  }
}

class _RevertLayout extends ConsumerWidget {
  const _RevertLayout();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pack = ref.watch(
      packNameProvider(ref.watch(packsProvider).value?.starting?.start ?? ''),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: () async {
          if (!await confirm(
            context,
            'Revert the screen to $pack?',
            'Every screen goes back to how $pack starts it. Your changes to '
                'the layout are lost; Undo brings them back.',
            'Revert',
          )) {
            return;
          }
          ref.read(selectionProvider.notifier).clear();
          if (!context.mounted) return;
          await editDocument(context, ref, (doc) => doc.resetLayout());
        },
        child: Text('Screen modified · Revert to $pack'),
      ),
    );
  }
}
