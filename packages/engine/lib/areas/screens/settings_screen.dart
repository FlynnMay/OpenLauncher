import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/areas/updates/update_controller.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';

class SettingsPage {
  const SettingsPage({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.open,
  });

  final IconData icon;
  final String title, subtitle;
  final Future<void> Function(BuildContext context) open;
}

final settingsPagesProvider = Provider<List<SettingsPage>>((ref) => const []);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Future<void> show(BuildContext context) => open(Navigator.of(context));

  static Future<void> open(NavigatorState navigator) =>
      navigator.push(MaterialPageRoute(builder: (_) => const SettingsScreen()));

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    Access access,
  ) async {
    final said = await _do(ref, 'os://device/access', {'access': access.name});
    if (!context.mounted || said == null) return;
    final (title, message) = switch (said.indexOf('\n')) {
      -1 => (access.label, said),
      final at => (said.substring(0, at), said.substring(at + 1)),
    };
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _update(BuildContext context, WidgetRef ref) async {
    final update = ref.read(updateStateProvider);
    if (update.busy) return;
    if (!update.available) {
      await _do(ref, 'launcher://updates/check');
      return;
    }
    final install = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('OpenLauncher ${update.latest}'),
        content: SingleChildScrollView(
          child: Text(
            update.notes.isEmpty
                ? 'The launcher restarts when the update is installed.'
                : update.notes,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Install'),
          ),
        ],
      ),
    );
    if (install == true) await _do(ref, 'launcher://updates/install');
  }

  static Future<String?> _do(
    WidgetRef ref,
    String address, [
    Map<String, Object?> args = const {},
  ]) async {
    try {
      return await ref
          .read(actionRunnerProvider)
          .run(Step(address, args: args));
    } on Object catch (error) {
      return 'It could not be done\n$error';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(updateStateProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListTileTheme(
            data: ListTileThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 27),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    'Settings',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const _Heading('Permissions'),
                for (final access in Access.values)
                  ListTile(
                    autofocus: access == Access.values.first,
                    leading: Icon(switch (access) {
                      Access.homeButton => Icons.home_outlined,
                      Access.notifications => Icons.notifications_outlined,
                    }),
                    title: Text(access.label),
                    subtitle: Text(access.use),
                    trailing: Text(switch (ref
                        .watch(accessProvider(access))
                        .value) {
                      true => 'Allowed',
                      false => 'Not allowed',
                      null => '',
                    }),
                    onTap: () => _change(context, ref, access),
                  ),
                const _Heading('Launcher'),
                for (final page in ref.watch(settingsPagesProvider))
                  ListTile(
                    leading: Icon(page.icon),
                    title: Text(page.title),
                    subtitle: Text(page.subtitle),
                    onTap: () => page.open(context),
                  ),
                ListTile(
                  leading: const Icon(Icons.system_update_alt),
                  title: const Text('Updates'),
                  subtitle: Text(
                    update.available && update.status == UpdateStatus.idle
                        ? '${update.summary}. Press to install.'
                        : update.summary,
                  ),
                  onTap: () => _update(context, ref),
                ),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('TV settings'),
                  onTap: () => _do(ref, 'os://device/settings'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
