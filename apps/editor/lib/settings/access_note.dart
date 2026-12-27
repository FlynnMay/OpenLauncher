import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';

class AccessNote extends ConsumerWidget {
  const AccessNote(this.access, {super.key});

  final Access access;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final said = await ref
        .read(actionRunnerProvider)
        .run(Step('os://device/access', args: {'access': access.name}));
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          said?.replaceAll('\n', ': ') ?? 'Opened on the TV. Allow it there.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(accessProvider(access)).value != false) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text('${access.label}: not allowed in the TV\'s settings.'),
          OutlinedButton(
            onPressed: () => _open(context, ref),
            child: const Text('Open on the TV'),
          ),
        ],
      ),
    );
  }
}
