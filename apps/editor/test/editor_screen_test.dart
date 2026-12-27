import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/editor_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/main.dart';
import 'package:openlauncher_editor/panels/catalogue.dart';
import 'package:openlauncher_editor/panels/inspector.dart';
import 'package:openlauncher_editor/panels/object_tree.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_editor/tv/tv_link.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_testing/fake_tv.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

final _entity = thing(
  id: 'system:app/a',
  category: appCategory,
  label: 'Alpha',
);

void main() {
  Future<WidgetRef> pump(
    WidgetTester tester,
    Size size, {
    HostPage? state,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tv = FakeTv(
      state ??
          HostPage(
            packs: [systemPack],
            nodes: [_entity],
            config: LauncherConfig(layout: homeLayout(['system:app/a'])),
            visuals: const [],
          ),
    );
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...tvOverrides,
          systemContents,
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith((ref) => tv.pushed.stream),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, r, _) {
              ref = r;
              return const EditorScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ref;
  }

  testWidgets('testing gives the screen the keyboard, and Esc is Back', (
    tester,
  ) async {
    await pump(tester, const Size(1600, 900));
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused?.findAncestorWidgetOfExactType<TvScreen>(), isNotNull);

    final over = TvScreen.navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('over')),
    );
    await tester.pumpAndSettle();
    expect(find.text('over'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('over'), findsNothing);
    await over;

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final stays = TvScreen.navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('stays')),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('stays'), findsOneWidget);
    TvScreen.navigator.currentState!.pop();
    await stays;
  });

  testWidgets('only testing moves the focus with the arrow keys', (
    tester,
  ) async {
    final ref = await pump(tester, const Size(1600, 900));
    Map<LogicalKeyboardKey, TraversalDirection> moves() => {
      for (final shortcuts in tester.widgetList<Shortcuts>(
        find.descendant(
          of: find.byType(TvScreen),
          matching: find.byType(Shortcuts),
        ),
      ))
        for (final MapEntry(:key, :value) in shortcuts.shortcuts.entries)
          if (key is SingleActivator && value is DirectionalFocusIntent)
            key.trigger: value.direction,
    };

    expect(moves(), isEmpty);
    ref.read(editorModeProvider.notifier).choose(EditorMode.test);
    await tester.pumpAndSettle();
    expect(moves(), {
      LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
      LogicalKeyboardKey.arrowRight: TraversalDirection.right,
      LogicalKeyboardKey.arrowUp: TraversalDirection.up,
      LogicalKeyboardKey.arrowDown: TraversalDirection.down,
    });
    ref.read(editorModeProvider.notifier).choose(EditorMode.edit);
    await tester.pumpAndSettle();
    expect(moves(), isEmpty);
  });

  Finder inTree(String label) =>
      find.descendant(of: find.byType(ObjectTree), matching: find.text(label));

  testWidgets('a press in the list of objects picks the thing out', (
    tester,
  ) async {
    final ref = await pump(tester, const Size(1600, 900));
    await tester.tap(find.text('Objects'));
    await tester.pumpAndSettle();
    expect(inTree('home'), findsOneWidget);

    await tester.tap(inTree('Alpha'));
    await tester.pumpAndSettle();
    final picked = ref.read(selectedProvider).single;
    expect(picked.item.handed.firstOrNull, 'system:app/a');

    final id = find.text('(ID: ${picked.item.id})');
    expect(id, findsOneWidget);
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    await tester.tap(id);
    await tester.pumpAndSettle();
    expect(copied, [
      {'text': picked.item.id},
    ]);

    await tester.tap(inTree('home'));
    await tester.pumpAndSettle();
    expect(ref.read(selectionProvider), isEmpty);
  });

  testWidgets('Delete in a text box is typing, not removing', (tester) async {
    final ref = await pump(tester, const Size(1600, 900));
    await tester.tap(find.text('Objects'));
    await tester.pumpAndSettle();
    await tester.tap(inTree('Alpha'));
    await tester.pumpAndSettle();
    final box = find.descendant(
      of: find.byType(Inspector),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(box.first);
    await tester.tap(box.first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(ref.read(selectionProvider), isNotEmpty);
    expect(inTree('Alpha'), findsOneWidget);
  });

  testWidgets('under a narrow screen the three take turns', (tester) async {
    await pump(tester, const Size(420, 900));
    await tester.tap(find.text('Objects'));
    await tester.pumpAndSettle();
    await tester.tap(inTree('Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Selected'), findsOneWidget);
    expect(find.text('Multi-select').hitTestable(), findsOneWidget);
  });

  testWidgets('a sidebar is only taken by an edge that has none', (
    tester,
  ) async {
    final ref = await pump(tester, const Size(1600, 900));
    Layout layout() => ref.read(configProvider).value!.layout;
    final screen = tester.getRect(find.byType(TvScreen));

    Future<void> drag(Offset to) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Sidebar')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveTo(screen.center);
      await tester.pump();
      await gesture.moveTo(to);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await drag(screen.center);
    expect(freeEdges(layout()), dockEdges);
    expect(ref.read(selectionProvider), isEmpty);

    await drag(screen.centerLeft + const Offset(10, 0));
    expect(ref.read(selectionProvider), {'left'});
    final left = layout().all.singleWhere((node) => node.id == 'left');
    expect(left.prefab, sidebarId);
    final drawn = drawnInstance(left);
    expect((drawn.dock, drawn.hiddenWhenClosed), ('left', false));

    await tester.tap(find.text('Objects'));
    await tester.pumpAndSettle();
    await tester.tap(inTree('home'));
    await tester.pumpAndSettle();
    expect(ref.read(selectionProvider), isEmpty);
    expect(find.text('Sidebars'), findsNothing);
    await tester.tap(inTree('Sidebar · Left'));
    await tester.pumpAndSettle();
    expect(ref.read(selectionProvider), {'left'});
    expect(find.text('Overlay'), findsOneWidget);
    expect(find.text('Dock'), findsOneWidget);
    expect(find.text('Collapsed size'), findsOneWidget);
    expect(find.text('Placed by its dock.'), findsOneWidget);
    expect(find.text('Sizing'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what can be added is under headings that close', (tester) async {
    final mine = thing(id: 'mine', category: 'launcher', label: 'Mine');
    await pump(
      tester,
      Size(1600, 1400),
      state: HostPage(
        packs: [systemPack],
        nodes: [
          thing(id: 'system:app/a', category: appCategory, label: 'Alpha'),
          thing(id: 'system:app/b', category: appCategory, label: 'Beta'),
          thing(id: 'system:clock', category: 'clock', label: 'Clock'),
          mine,
        ],
        config: LauncherConfig(
          layout: homeLayout(['system:app/a']),
          nodes: [mine],
          prefabs: [
            Prefab(
              id: 'own',
              name: 'My prefab',
              root: Node.layout(id: 'root'),
            ),
            Prefab(
              id: 'system:clock',
              name: 'Edited clock',
              root: Node.layout(
                id: 'root',
                vars: const {
                  'clock': Variable(
                    null,
                    type: VarType.entity,
                    accepts: ['clock'],
                  ),
                },
              ),
            ),
          ],
        ),
        visuals: const [
          (module: 'icon', label: 'Icon', w: 1, h: 1, values: {}),
        ],
      ),
    );
    Finder offered(String label) =>
        find.descendant(of: find.byType(Catalogue), matching: find.text(label));
    const headings = [
      'Primitives',
      'System',
      'Prefabs',
      'Entities',
      'Apps',
      'User prefabs',
    ];
    String over(String label) {
      final top = tester.getTopLeft(offered(label).last).dy;
      return headings.lastWhere(
        (heading) => tester.getTopLeft(offered(heading)).dy < top,
      );
    }

    final tops = [
      for (final heading in headings) tester.getTopLeft(offered(heading)).dy,
    ];
    expect(tops, [...tops]..sort());
    for (final gone in ['Components', 'Buttons', 'Folders']) {
      expect(offered(gone), findsNothing);
    }
    expect(over('Icon'), 'Primitives');
    expect(over('Button'), 'Prefabs');
    expect(over('Empty'), 'Primitives');
    expect(offered('Layout'), findsNothing);
    expect(over('Section'), 'Prefabs');
    expect(over('Sidebar'), 'Prefabs');
    expect(over('Folder'), 'Prefabs');
    expect(over('Clock'), 'Entities');
    expect(over('Edited clock'), 'Prefabs');
    expect(over('My prefab'), 'User prefabs');
    expect(over('Mine'), 'User prefabs');
    expect(over('Beta'), 'Apps');

    await tester.tap(offered('Apps'));
    await tester.pumpAndSettle();
    expect(offered('Beta'), findsNothing);
    expect(offered('Clock'), findsWidgets);
    await tester.tap(offered('System'));
    await tester.pumpAndSettle();
    expect(offered('Templates'), findsNothing);
    expect(offered('Clock'), findsNothing);
    expect(offered('My prefab'), findsOneWidget);

    final search = find.descendant(
      of: find.byType(Catalogue),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, 'bet');
    await tester.pumpAndSettle();
    expect(offered('Beta'), findsWidgets);
    expect(offered('Primitives'), findsNothing);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(offered('Beta'), findsNothing);
    await tester.tap(offered('System'));
    await tester.pumpAndSettle();
    expect(offered('Clock'), findsWidgets);
    expect(offered('Beta'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
