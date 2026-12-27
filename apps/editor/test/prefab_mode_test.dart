import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/controls/choice_box.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/main.dart';
import 'package:openlauncher_editor/panels/catalogue.dart';
import 'package:openlauncher_editor/panels/object_tree.dart';
import 'package:openlauncher_editor/settings/prefab_settings.dart';
import 'package:openlauncher_editor/settings/variables_settings.dart';
import 'package:openlauncher_editor/stage/prefab_bar.dart';
import 'package:openlauncher_editor/stage/prefab_screen.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_editor/tv/tv_link.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_testing/fake_tv.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

final _alpha = thing(
  id: 'system:app/a',
  category: appCategory,
  label: 'Alpha',
  inbox: true,
);

void main() {
  Future<WidgetRef> pump(WidgetTester tester, {LauncherConfig? config}) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tv = FakeTv(
      HostPage(
        packs: [systemPack],
        nodes: [_alpha],
        config: config ?? LauncherConfig(layout: homeLayout(['system:app/a'])),
        visuals: const [
          (module: 'text', label: 'Text', w: 2, h: 1, values: {}),
        ],
      ),
      shippedPrefabs: systemPrefabs,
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

  Finder inTree(String label) =>
      find.descendant(of: find.byType(ObjectTree), matching: find.text(label));
  Finder onStage(String label) => find.descendant(
    of: find.byType(PrefabScreen),
    matching: find.text(label),
  );

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  testWidgets('a prefab is opened and edited with the editor\'s own tools', (
    tester,
  ) async {
    final ref = await pump(tester);
    Prefab card() => ref
        .read(configProvider)
        .value!
        .prefabs
        .singleWhere((prefab) => prefab.id == cardPrefabId);

    await press(
      tester,
      find.descendant(
        of: find.byType(PrefabList),
        matching: find.text('Prefabs'),
      ),
    );
    expect(find.text('1 instance · System'), findsNWidgets(2));
    await press(
      tester,
      find.descendant(
        of: find.byType(PrefabList),
        matching: find.byTooltip('Open App card'),
      ),
    );
    expect(find.byType(PrefabScreen), findsOneWidget);
    expect(find.byType(TvScreen), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PrefabBar),
        matching: find.text('App card'),
      ),
      findsOneWidget,
    );
    expect(onStage('Alpha'), findsNWidgets(2));
    expect(ref.read(configProvider).value!.prefabs, isEmpty);

    expect(find.byType(PrefabDetails), findsOneWidget);
    expect(find.text('Variables'), findsOneWidget);

    await press(tester, find.text('Objects'));
    for (final id in ['root', 'picture', 'name']) {
      expect(inTree(id), findsOneWidget);
    }
    await tester.tap(onStage('Alpha').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(ref.read(selectionProvider), {'name'});
    expect(find.text('Visible'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await press(tester, find.text('Add'));
    expect(find.text('Sidebar'), findsNothing);
    expect(find.text('New folder'), findsNothing);
    await press(
      tester,
      find.descendant(of: find.byType(Catalogue), matching: find.text('Text')),
    );
    expect(card().root.children.map((part) => part.id), [
      'picture',
      'name',
      'text',
    ]);

    ref.read(prefabTrailProvider.notifier).drawAt(36);
    ref.read(prefabTrailProvider.notifier).show('row');
    await tester.pumpAndSettle();
    await press(tester, find.text('Objects'));
    await press(tester, inTree('name'));
    expect(find.text('Variant overrides'), findsOneWidget);
    await press(tester, find.text('Visible'));
    Object? visible() =>
        ((card().variants['row']!.overrides['name']!['modules']!
                as Map)['visibility']
            as Map?)?['visible'];
    expect(visible(), false);
    expect(card().root.children.every((part) => !part.hidden), isTrue);
    expect(inTree('Text · hidden'), findsOneWidget);
    await press(tester, find.byTooltip('Revert').last);
    expect(visible(), isNull);
    await press(tester, find.text('Add'));
    await press(
      tester,
      find.descendant(of: find.byType(Catalogue), matching: find.text('Text')),
    );
    expect(find.textContaining('Variants share'), findsOneWidget);
    expect(card().root.children, hasLength(3));

    final stacked = card().rootAs('stacked').toJson();
    final row = card().rootAs('row').toJson();
    await makeDefaultVariant(
      tester.element(find.byType(EditorScreen)),
      ref,
      'row',
    );
    await tester.pumpAndSettle();
    expect(card().variants.keys, ['row', 'stacked']);
    expect(card().isBase('row'), isTrue);
    expect(card().root.toJson(), row);
    expect(card().rootAs('stacked').toJson(), stacked);
    await makeDefaultVariant(
      tester.element(find.byType(EditorScreen)),
      ref,
      'stacked',
    );
    await tester.pumpAndSettle();
    expect(card().variants.keys, ['stacked', 'row']);
    expect(card().root.toJson(), stacked);
    expect(card().rootAs('row').toJson(), row);

    await press(tester, find.byTooltip('Back to the home screen'));
    expect(find.byType(TvScreen), findsOneWidget);
    expect(ref.read(prefabModeProvider), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the quick actions open where they show, to be edited', (
    tester,
  ) async {
    final ref = await pump(tester);
    openPrefab(ref, 'system:quick-actions');
    await tester.pumpAndSettle();
    for (final label in ['Alpha', 'Open', 'App info', 'Uninstall', 'Remove']) {
      expect(onStage(label), findsOneWidget, reason: label);
    }
    await tester.tap(onStage('App info'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(ref.read(selectionProvider), {'info'});
    expect(onStage('Remove'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a folder is an instance its prefab reaches', (tester) async {
    final ref = await pump(
      tester,
      config: LauncherConfig(
        layout: homeLayout(['system:app/a']).withContainer(
          'home/root',
          (root) => root.copyWith(
            children: [
              ...root.children,
              folderOf('games', title: 'Games'),
            ],
          ),
        ),
      ),
    );
    await press(
      tester,
      find.descendant(
        of: find.byType(PrefabList),
        matching: find.text('Prefabs'),
      ),
    );
    expect(find.text('1 instance · System'), findsWidgets);
    openPrefab(ref, 'system:folder');
    await tester.pumpAndSettle();
    expect(find.textContaining('Template'), findsNothing);
    final games = ref
        .read(configProvider)
        .value!
        .layout
        .all
        .singleWhere((node) => node.id == 'games');
    expect(drawnInstance(games).style, systemPrefab(folderId).root.style);
    expect(drawnInstance(games).name, 'Games');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a container is made a prefab; deleting it unpacks the instance',
    (tester) async {
      final ref = await pump(
        tester,
        config: LauncherConfig(
          layout: homeLayout(['system:app/a']).copyWith(inbox: 'home/root'),
        ),
      );
      LauncherConfig config() => ref.read(configProvider).value!;
      await press(tester, find.text('Objects'));
      await press(tester, inTree('Layout'));
      await press(tester, find.text('Create prefab'));
      await tester.enterText(find.byType(TextField).last, 'Shelf');
      await press(tester, find.widgetWithText(FilledButton, 'Add'));
      expect(config().prefabs.single.id, 'shelf');
      expect(config().prefabs.single.root.children.single.handed, [
        'system:app/a',
      ]);
      final instance = config().layout.all.singleWhere(
        (item) => item.prefab == 'shelf',
      );
      expect((instance.id, instance.prefab), ('main', 'shelf'));
      expect(config().layout.removed, {'system:app/a'});

      expect(
        find.descendant(
          of: find.byType(ObjectTree),
          matching: find.byIcon(prefabIcon),
        ),
        findsNWidgets(2),
      );
      expect(find.byTooltip('Prefab: Shelf'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(InstanceSettings),
          matching: find.text('Shelf'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(InstanceSettings),
          matching: find.byType(ChoiceBox<String>),
        ),
        findsNothing,
      );

      expect(find.byTooltip('Rename'), findsNothing);
      await press(tester, find.widgetWithText(OutlinedButton, 'Open'));
      expect(ref.read(prefabModeProvider)?.id, 'shelf');
      expect(find.text('1 instance'), findsOneWidget);

      await press(tester, find.text('Delete'));
      expect(
        find.textContaining('1 instance will be unpacked'),
        findsOneWidget,
      );
      await press(tester, find.widgetWithText(FilledButton, 'Delete'));
      expect(ref.read(prefabModeProvider), isNull);
      expect(config().prefabs, isEmpty);
      final back = config().layout.container('main')!;
      expect(back.children.single.handed, ['system:app/a']);
      expect(config().layout.removed, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a prefab opened from inside another is on the trail back', (
    tester,
  ) async {
    final ref = await pump(
      tester,
      config: LauncherConfig(
        layout: homeLayout(['system:app/a']),
        prefabs: [
          Prefab(
            id: 'inner',
            name: 'Inner',
            root: Node.layout(
              id: 'root',
              mode: LayoutMode.column,
              vars: const {'source': Variable(null, type: VarType.entity)},
              children: [
                drawn(
                  'label',
                  textModule.name,
                  values: const {'text': '{{source.label}}'},
                ),
              ],
            ),
          ),
          Prefab(
            id: 'outer',
            name: 'Outer',
            root: Node.layout(
              id: 'root',
              mode: LayoutMode.column,
              vars: const {'source': Variable(null, type: VarType.entity)},
              children: const [
                Node(
                  id: 'in',
                  prefab: 'inner',
                  modules: {
                    'variables': {
                      'source': {'value': '{{source.id}}', 'type': 'entity'},
                    },
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
    Finder crumb(String name) => find.descendant(
      of: find.byType(PrefabBar),
      matching: find.widgetWithText(TextButton, name),
    );
    openPrefab(ref, 'outer');
    await tester.pumpAndSettle();
    expect(onStage('Alpha'), findsOneWidget);
    await press(tester, find.text('Objects'));
    await press(tester, inTree('in'));
    await press(tester, find.widgetWithText(OutlinedButton, 'Open'));
    expect(ref.read(prefabTrailProvider).map((step) => step.id), [
      'outer',
      'inner',
    ]);
    expect(onStage('Alpha'), findsOneWidget);
    expect(inTree('label'), findsOneWidget);
    expect(crumb('Home screen'), findsOneWidget);
    expect(crumb('Outer'), findsOneWidget);
    expect(find.byTooltip('Back to Outer'), findsOneWidget);

    await press(tester, crumb('Outer'));
    expect(ref.read(prefabModeProvider)?.id, 'outer');
    expect(ref.read(selectionProvider), {'in'});
    expect(onStage('Alpha'), findsOneWidget);
    expect(crumb('Outer'), findsNothing);

    await press(tester, find.widgetWithText(OutlinedButton, 'Open'));
    await press(tester, find.byTooltip('Back to Outer'));
    expect(ref.read(prefabModeProvider)?.id, 'outer');
    await press(tester, find.widgetWithText(OutlinedButton, 'Open'));
    await press(tester, crumb('Home screen'));
    expect(ref.read(prefabTrailProvider), isEmpty);
    expect(find.byType(TvScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an instance has a field for each exposed variable', (
    tester,
  ) async {
    var own = const <String, Variable>{};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [nodesProvider.overrideWith((ref) async => const [])],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => InstanceVariables(
                declared: const {
                  'size': Variable(3, type: VarType.number),
                  'secret': Variable(1, exposed: false),
                  'worked': Variable(null, when: '{{size}}'),
                },
                own: own,
                onChanged: (next) => setState(() => own = next),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('size'), findsOneWidget);
    expect(find.text('secret'), findsNothing);
    expect(find.text('worked'), findsNothing);
    expect(find.byTooltip('Revert to prefab'), findsNothing);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect((own['size']!.value, own['size']!.type), (4, VarType.number));
    await tester.tap(find.byTooltip('Revert to prefab'));
    await tester.pumpAndSettle();
    expect(own, isEmpty);
  });

  testWidgets('a card variable typed as a premade field shows that field', (
    tester,
  ) async {
    var own = const <String, Variable>{};
    final location = FieldSpec.fromJson({
      'type': 'choice',
      'label': 'Location',
      'help': 'Empty uses the System setting.',
      'from': {'url': 'https://x.test/?q={{query}}', 'label': '{{row.name}}'},
    })!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nodesProvider.overrideWith((ref) async => const []),
          packsProvider.overrideWith(
            (ref) async => Packs([
              Pack(
                id: 'system',
                name: 'System',
                fields: {'location': location},
              ),
            ]),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: InstanceVariables(
              declared: const {
                'place': Variable(
                  '',
                  type: VarType.field,
                  field: 'system:location',
                ),
              },
              own: own,
              onChanged: (next) => own = next,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Location'), findsOneWidget);
    expect(find.text('Empty uses the System setting.'), findsOneWidget);
  });
}
