import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_editor/controls/busy.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_engine/areas/updates/update_controller.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/operations.dart';

class UpdateSettings extends ConsumerStatefulWidget {
  const UpdateSettings({super.key});

  @override
  ConsumerState<UpdateSettings> createState() => _UpdateSettingsState();
}

class _UpdateSettingsState extends ConsumerState<UpdateSettings> with Busy {
  Future<void> _do(String verb) => whileBusy(() async {
    final messenger = ScaffoldMessenger.of(context);
    final said = await ref
        .read(actionRunnerProvider)
        .run(Step('${Operation.launcher}updates/$verb'));
    if (said == null) return;
    messenger.showSnackBar(
      SnackBar(content: Text(said.replaceAll('\n', ': '))),
    );
  });

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(configProvider).value;
    if (config == null) return const SizedBox.shrink();
    final update = ref.watch(updateStateProvider);
    final working = busy || update.busy;
    return Section('Updates', open: false, [
      ...optionFields(
        options: UpdateOptions.options,
        values: config.updates.toJson(),
        onChanged: (updates) => setSettings(context, ref, {'updates': updates}),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(update.summary),
      ),
      if (update.status == UpdateStatus.downloading)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LinearProgressIndicator(value: update.progress),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: working ? null : () => _do('check'),
            child: const Text('Check for updates'),
          ),
          if (update.available)
            FilledButton(
              onPressed: working ? null : () => _do('install'),
              child: const Text('Install'),
            ),
        ],
      ),
    ]);
  }
}
