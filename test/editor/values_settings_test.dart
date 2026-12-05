import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/editor/settings/settings.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';

void main() {
  testWidgets("the user's entities are made in the form, actions and all", (
    tester,
  ) async {
    var nodes = <Node>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          launcherPlatformProvider.overrideWithValue(
            FakeLauncherPlatform(const [], const []),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ValuesSettings(
                  nodes: nodes,
                  onNodes: (next) => setState(() => nodes = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> name(String add, String name) async {
      await tester.ensureVisible(find.text(add));
      await tester.tap(find.text(add));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        name,
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Values'));
    await tester.pumpAndSettle();
    await name('Add entity', 'Plex Shortcut');
    // Its id comes from its name; until told otherwise it asks an address.
    expect(nodes.single.id, 'plex-shortcut');
    expect(nodes.single.name, 'Plex Shortcut');
    expect(nodes.single.source?.inline, containsPair('every', 60));

    await name('Add action', 'open');
    // The first operation there is, with nothing bound: the step says it all.
    expect(nodes.single.actions, const {
      'open': Action(operation: 'os://apps/launch', args: {'package': []}),
    });
    await tester.enterText(
      find.widgetWithText(TextField, 'package'),
      'com.plexapp',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(nodes.single.actions, const {
      'open': Action(
        operation: 'os://apps/launch',
        bound: {'package': 'com.plexapp'},
      ),
    });

    // Timers of what it reads end with it.
    await tester.pumpWidget(const SizedBox());
  });
}
