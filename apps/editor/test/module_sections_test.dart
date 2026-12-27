import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/edits/module_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/number_field.dart';
import 'package:openlauncher_editor/controls/search_box.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/modules/module_sections.dart';
import 'package:openlauncher_editor/modules/prefab_rules_editor.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';

Node changed(Node node, void Function(Handle node) how) {
  final layout = Layout(
    inbox: 'wrap',
    startup: const Startup('home'),
    screens: [
      Screen(
        id: 'home',
        root: Node.layout(id: 'wrap', children: [node]),
      ),
    ],
  );
  final prefabs = {for (final prefab in systemPrefabs) prefab.id: prefab};
  final document = Document(layout: layout, prefabs: prefabs);
  how(document.node(node.id));
  return document.layout.all.firstWhere((one) => one.id == node.id);
}

void main() {
  testWidgets("the launcher's prefabs have their rule; others are added", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final own = systemPrefabs.first.copyWith(
      id: 'big-entity',
      name: 'Big entity',
    );
    var container = Node.layout(id: 'p');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => PrefabRulesSettings(
                  prefabs: {
                    for (final prefab in [...systemPrefabs, own])
                      prefab.id: prefab,
                  },
                  containers: [container],
                  onChanged: (how) =>
                      setState(() => container = how(container)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('App card'), findsOneWidget);
    expect(find.text('Folder card'), findsOneWidget);
    expect(find.text('Big entity'), findsNothing);
    expect(container.prefabRules, isEmpty);

    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big entity').last);
    await tester.pumpAndSettle();
    expect(container.prefabRules, {
      'big-entity': {'variant': 'stacked'},
    });
    expect(find.text('Add rule'), findsNothing);

    await tester.tap(find.text('Remove rule for Big entity'));
    await tester.pumpAndSettle();
    expect(container.prefabRules, isEmpty);
    expect(find.text('Add rule'), findsOneWidget);
    expect(find.textContaining('Remove rule for App card'), findsNothing);
  });

  testWidgets('scrolling each way is a tick box', (tester) async {
    tester.view.physicalSize = const Size(500, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var container = Node.layout(id: 'p');
    var changes = 0;
    late StateSetter redraw;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  redraw = setState;
                  return ModuleSections(
                    nodes: [container],
                    parents: const [],
                    changeEach: (how) => setState(() {
                      changes++;
                      container = changed(container, how);
                    }),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    bool? ticked(String label) => tester
        .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, label))
        .value;
    expect(
      (ticked('Horizontal scroll'), ticked('Vertical scroll')),
      (false, true),
    );

    await tester.tap(find.text('Horizontal scroll'));
    await tester.pump();
    await tester.tap(find.text('Vertical scroll'));
    await tester.pump();
    expect((container.scrollsAcross, container.scrollsDown), (true, false));
    expect(container.scroll, containsPair('down', false));
    expect(changes, 2);
    await tester.tap(find.text('Vertical scroll'));
    await tester.pump();
    expect(container.scroll, containsPair('down', true));

    expect(find.text('Thickness'), findsNothing);
    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progress').last);
    await tester.pumpAndSettle();
    expect(container.scrollbar, 'progress');
    expect(find.text('Show scroll bar'), findsOneWidget);
    for (final prop in stylePropsOf(scrollbarStyle)) {
      expect(find.text(prop.label), findsOneWidget, reason: prop.key);
    }
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(NumberField, 'Thickness'),
        matching: find.byTooltip('Increase'),
      ),
    );
    await tester.pump();
    expect(container.scroll, containsPair('scrollbarSize', 7));
    await tester.tap(find.text('Vertical scroll'));
    await tester.pump();
    expect(container.scrollsDown, isFalse);
    await tester.tap(find.text('Horizontal scroll'));
    await tester.pump();
    expect(container.scrollbar, isNull);
    expect(find.text('Scroll bar look'), findsNothing);
    expect(find.text('Thickness'), findsNothing);
    await tester.tap(find.text('Vertical scroll'));
    await tester.pump();
    expect(container.scrollbar, 'progress');

    redraw(
      () => container = Node.layout(
        id: 'p',
        mode: LayoutMode.row,
        scroll: const {},
      ),
    );
    await tester.pump();
    expect(
      (ticked('Horizontal scroll'), ticked('Vertical scroll')),
      (false, false),
    );

    redraw(
      () => container = Node.layout(
        id: 'p',
        mode: LayoutMode.column,
        scroll: const {},
      ),
    );
    await tester.pump();
    changes = 0;
    await tester.tap(find.text('Vertical scroll'));
    await tester.pump();
    expect((container.scroll['down'], container.scrollsDown), (true, true));
    expect(changes, 1);
    await tester.tap(find.text('Horizontal scroll'));
    await tester.pump();
    expect(container.scrollsAcross, isFalse);
  });

  group('adding and removing modules', () {
    test('a module brings what it needs, and keeps it', () {
      const text = Node(
        id: 't',
        modules: {
          'text': {'text': 'Hi'},
        },
      );
      final scrolled = withAdded(text, scrollModule);
      expect(scrolled.modules.keys, ['text', 'layout', 'scroll']);
      expect(needing(scrolled, layoutModule), ['Scroll']);
      expect(needing(scrolled, textModule), isEmpty);
    });

    test('without its Layout, children keep their places in it', () {
      final grid = Node.layout(
        id: 'g',
        columns: 4,
        children: [
          Node.layout(id: 'a', w: 2),
          Node.layout(id: 'b', w: 2, h: 2),
        ],
      );
      final free = withRemoved(grid, layoutModule);
      expect(free.mode, LayoutMode.free);
      expect(free.children.map((child) => child.transform.toJson()), [
        {
          'anchors': [0, 0, 0.5, 0.5],
        },
        {
          'anchors': [0.5, 0, 1, 1],
        },
      ]);
      expect(free.children.every((child) => !child.added('sizing')), isTrue);

      final row = withRemoved(
        Node.layout(
          id: 'r',
          mode: LayoutMode.row,
          children: [
            Node.layout(id: 'a'),
            Node.layout(id: 'b'),
          ],
        ),
        layoutModule,
      );
      expect(row.children.map((child) => child.transform.toJson()), [
        {
          'anchors': [0, 0, 0.5, 1],
        },
        {
          'anchors': [0.5, 0, 1, 1],
        },
      ]);
    });

    test('an instance stores only what differs from its prefab', () {
      final prefabs = {for (final prefab in systemPrefabs) prefab.id: prefab};
      const button = Node(id: 'b', prefab: 'system:button');
      expect(resolved(button, prefabs).focusScale, 1.03);

      final grown = withInstanceValue(
        button,
        focusModule,
        'scale',
        null,
        prefabs,
      );
      expect(grown.modules['focus'], {'scale': FocusModule.defaultScale});
      final back = withInstanceValue(grown, focusModule, 'scale', 103, prefabs);
      expect(back.modules, isEmpty);
      expect(
        withInherited(grown, focusModule, 'scale', prefabs).modules,
        isEmpty,
      );

      final off = withSwitch(button, focusModule, false, prefabs);
      expect(off.modules['focus'], {enabledKey: false});
      expect(withSwitch(off, focusModule, true, prefabs).modules, isEmpty);
    });
  });

  testWidgets('a module is added from a search, switched off and removed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var node = const Node(
      id: 't',
      modules: {
        'text': {'text': 'Hi'},
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ModuleSections(
                  nodes: [node],
                  parents: const [],
                  changeEach: (how) =>
                      setState(() => node = changed(node, how)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SectionHeader, 'Text'), findsOneWidget);
    expect(find.widgetWithText(SectionHeader, 'Style'), findsNothing);

    await tester.tap(find.byType(SearchBox));
    await tester.pumpAndSettle();
    expect(find.text('Picture'), findsNothing);
    expect(find.text('Slot'), findsNothing, reason: 'only in a prefab');
    await tester.ensureVisible(find.text('Focus').last);
    await tester.tap(find.text('Focus').last);
    await tester.pumpAndSettle();
    expect(node.focusable, isTrue);
    expect(find.text('Focused size %'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SectionHeader, 'Focus'),
        matching: find.byType(Checkbox),
      ),
    );
    await tester.pumpAndSettle();
    expect((node.added('focus'), node.focusable), (true, false));
    expect(find.text('Focused size %'), findsOneWidget);
    expect(find.textContaining('Switched off'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SectionHeader, 'Focus'),
        matching: find.byTooltip('Module menu'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove module'));
    await tester.pumpAndSettle();
    expect(node.added('focus'), isFalse);
    expect(find.widgetWithText(SectionHeader, 'Focus'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("an instance switches off its prefab's module, not removes it", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var node = const Node(id: 'b', prefab: 'system:button');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ModuleSections(
                  nodes: [node],
                  parents: const [],
                  changeEach: (how) =>
                      setState(() => node = changed(node, how)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final focus = find.widgetWithText(SectionHeader, 'Focus');
    await tester.tap(
      find.descendant(of: focus, matching: find.byType(Checkbox)),
    );
    await tester.pumpAndSettle();
    expect(node.modules, {
      'focus': {enabledKey: false},
    });
    await tester.tap(
      find.descendant(of: focus, matching: find.byTooltip('Module menu')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Remove (its prefab gives it)'), findsOneWidget);
    expect(
      tester
          .widget<PopupMenuItem<VoidCallback>>(
            find.ancestor(
              of: find.text('Remove (its prefab gives it)'),
              matching: find.byType(PopupMenuItem<VoidCallback>),
            ),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('every node has Visibility: it cannot be added or removed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var node = Node.layout(id: 'p');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          configStoreProvider.overrideWithValue(MemoryConfigStore()),
          capabilitiesProvider.overrideWithValue(
            FakeDevice(const [], const []).capabilities,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ModuleSections(
                  nodes: [node],
                  parents: const [],
                  changeEach: (how) =>
                      setState(() => node = changed(node, how)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final section = find.widgetWithText(SectionHeader, 'Visibility');
    expect(section, findsOneWidget);
    expect(
      find.descendant(of: section, matching: find.byType(Checkbox)),
      findsNothing,
    );
    expect(
      find.descendant(of: section, matching: find.byTooltip('Module menu')),
      findsNothing,
    );
    expect(node.modules, isNot(contains('visibility')));
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Visible'));
    await tester.pumpAndSettle();
    expect(node.hidden, isTrue);
    expect(
      node.toJson()['modules'],
      containsPair('visibility', {'visible': false}),
    );
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Visible'));
    await tester.pumpAndSettle();
    expect(node.hidden, isFalse);
    expect(node.toJson()['modules'], isNot(contains('visibility')));
  });
}
