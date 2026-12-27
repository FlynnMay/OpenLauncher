import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_editor/editing/history.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/main.dart';
import 'package:openlauncher_editor/panels/object_tree.dart';
import 'package:openlauncher_editor/tv/tv_link.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_testing/fake_tv.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

final _entities = [
  thing(id: 'system:app/a', category: appCategory, label: 'Alpha'),
  thing(id: 'system:app/b', category: appCategory, label: 'Beta'),
];

HostPage _state() => HostPage(
  nodes: _entities,
  config: LauncherConfig(layout: homeLayout(['system:app/a', 'system:app/b'])),
  visuals: const [],
);

void main() {
  group('history', () {
    late FakeTv tv;
    late ProviderContainer container;

    setUp(() async {
      tv = FakeTv(_state());
      container = ProviderContainer(
        overrides: [
          ...tvOverrides,
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith((ref) => tv.pushed.stream),
        ],
      );
      addTearDown(container.dispose);
      container.listen(configProvider, (_, _) {});
      await container.read(configProvider.future);
    });

    LauncherConfig config() => container.read(configProvider).value!;
    Future<void> send(List<SliceEdit> edits) async {
      await container.read(hostLinkProvider).run(Edit(edits));
      await pumpEventQueue();
    }

    Future<void> setting(String key, Object? value) => send([
      SliceEdit(const DocumentAddress(), [SetSetting(key, value)]),
    ]);

    Future<void> entry(String key, String name, Object? value) => send([
      SliceEdit(const DocumentAddress(), [SetEntry(key, name, value)]),
    ]);
    EditorHistory history() => container.read(historyProvider.notifier);
    Moments moments() => container.read(historyProvider);

    Future<void> takeOff(String node) async {
      await container
          .read(hostLinkProvider)
          .run(
            Edit([
              for (final item in config().layout.items)
                if (item.handed.contains(node))
                  SliceEdit(NodeAddress(item.id), const [RemoveNode()]),
            ]),
          );
      await pumpEventQueue();
    }

    bool placed(String id) =>
        config().layout.items.any((item) => item.handed.contains(id));

    test('a change is undone and redone, with what was selected', () async {
      final card = config().layout.items
          .firstWhere((item) => item.handed.contains('system:app/a'))
          .id;
      container.read(selectionProvider.notifier).tap(card, adding: false);
      await takeOff('system:app/a');
      container.read(selectionProvider.notifier).clear();
      expect(placed('system:app/a'), isFalse);
      expect(moments().past, hasLength(1));

      await history().undo();
      await pumpEventQueue();
      expect(placed('system:app/a'), isTrue);
      expect(container.read(selectionProvider), {card});
      expect(moments().past, isEmpty);
      expect(moments().future, hasLength(1));
      expect(tv.sent, ['edit', 'undo']);

      await history().redo();
      await pumpEventQueue();
      expect(placed('system:app/a'), isFalse);
      expect(container.read(selectionProvider), isEmpty);
      expect(moments().past, hasLength(1));
      expect(moments().future, isEmpty);

      await history().redo();
      expect(tv.sent, hasLength(3));
    });

    test('a new change drops what could be redone', () async {
      await takeOff('system:app/a');
      await history().undo();
      await takeOff('system:app/b');
      expect(moments().future, isEmpty);
      await history().undo();
      await pumpEventQueue();
      expect(placed('system:app/a') && placed('system:app/b'), isTrue);
    });

    test('names, pictures and wallpapers are steps like any other', () async {
      await entry('overrides', 'system:app/a', {'name': 'Films'});
      await setting('wallpapers', ['/media/w-1.png']);
      await entry('overrides', 'system:app/b', {
        'modules': {
          'variables': {
            'icon': {'value': 'host://files/p.png'},
          },
        },
      });
      expect(moments().past, hasLength(3));

      await history().undo();
      await pumpEventQueue();
      expect(config().overrides.keys, ['system:app/a']);
      expect(config().wallpapers, hasLength(1));
      await history().undo();
      await history().undo();
      await pumpEventQueue();
      expect(config().wallpapers, isEmpty);
      expect(config().overrides, isEmpty);
      expect(tv.sent, [
        'config overrides',
        'config wallpapers',
        'config overrides',
        'undo',
        'undo',
        'undo',
      ]);
    });

    test('a layout edit and a setting changed together are one step', () async {
      final card = config().layout.items
          .firstWhere((item) => item.handed.contains('system:app/a'))
          .id;
      await send([
        SliceEdit(NodeAddress(card), const [RemoveNode()]),
        const SliceEdit(DocumentAddress(), [
          SetEntry('overrides', 'system:app/b', {'name': 'Series'}),
        ]),
      ]);
      expect(tv.sent, ['edit + config overrides']);
      expect(moments().past, hasLength(1));

      await history().undo();
      await pumpEventQueue();
      expect(placed('system:app/a'), isTrue);
      expect(config().overrides, isEmpty);
    });

    test('the open prefab is part of the step', () async {
      await entry('overrides', 'system:app/a', {'name': 'Films'});
      container.read(prefabTrailProvider.notifier).open('system:app-card');
      await history().undo();
      expect(container.read(prefabTrailProvider), isEmpty);
      await history().redo();
      expect(container.read(prefabTrailProvider).single.id, 'system:app-card');
    });

    test('only the newest steps are kept', () async {
      for (var i = 0; i <= EditorHistory.limit; i++) {
        await setting('wallpaperEvery', i + 1);
      }
      expect(moments().past, hasLength(EditorHistory.limit));
    });

    test('a TV with nothing to undo starts the history again', () async {
      await takeOff('system:app/a');
      tv.restart();
      await expectLater(history().undo(), throwsA(isA<EditRefused>()));
      expect(moments().past, isEmpty);
      expect(moments().future, isEmpty);
    });
  });

  Future<WidgetRef> pump(WidgetTester tester, FakeTv tv, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...tvOverrides,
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

  testWidgets('an edit the TV refuses is said, and is not a step to undo', (
    tester,
  ) async {
    final tv = FakeTv(_state())..editRefusal = 'That layout is gone.';
    final ref = await pump(tester, tv, const Size(1600, 900));
    await tester.tap(find.text('Objects'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ObjectTree),
        matching: find.text('Alpha'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('That layout is gone.'), findsOneWidget);
    expect(ref.read(historyProvider).past, isEmpty);
    expect(
      ref
          .read(configProvider)
          .value!
          .layout
          .items
          .any((item) => item.handed.contains('system:app/a')),
      isTrue,
    );
  });

  testWidgets('Ctrl+Z brings back what Delete removed, selected again', (
    tester,
  ) async {
    final ref = await pump(tester, FakeTv(_state()), const Size(1600, 900));
    bool placed() => ref
        .read(configProvider)
        .value!
        .layout
        .items
        .any((item) => item.handed.contains('system:app/a'));
    IconButton button(String tooltip) => tester.widget(
      find.widgetWithIcon(IconButton, switch (tooltip) {
        'undo' => Icons.undo,
        _ => Icons.redo,
      }),
    );
    expect(button('undo').onPressed, isNull);
    expect(button('redo').onPressed, isNull);

    await tester.tap(find.text('Objects'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ObjectTree),
        matching: find.text('Alpha'),
      ),
    );
    await tester.pumpAndSettle();
    final picked = ref.read(selectionProvider);
    expect(picked, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(placed(), isFalse);
    expect(ref.read(selectionProvider), isEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(placed(), isTrue);
    expect(ref.read(selectionProvider), picked);
    expect(button('redo').onPressed, isNotNull);

    await tester.tap(find.byIcon(Icons.redo));
    await tester.pumpAndSettle();
    expect(placed(), isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(placed(), isFalse);
  });
}
