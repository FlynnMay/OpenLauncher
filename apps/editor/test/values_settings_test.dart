import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_editor/settings/values_settings.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_testing/host.dart';

void main() {
  testWidgets("the user's nodes are made in the form, actions and all", (
    tester,
  ) async {
    var nodes = <Node>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...localHost(),
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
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
    await name('Add value', 'Plex Shortcut');
    expect(nodes.single.id, 'plex-shortcut');
    expect(nodes.single.name, 'Plex Shortcut');
    expect(nodes.single.source?.inline, containsPair('every', 60));

    await name('Add action', 'open');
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

    await tester.pumpWidget(const SizedBox());
  });
}
