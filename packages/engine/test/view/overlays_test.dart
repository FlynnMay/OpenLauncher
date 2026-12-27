import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_adapters_fake/fake_device.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_service.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_state.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';
import 'package:openlauncher_engine/view/geometry.dart';
import 'package:openlauncher_engine/view/home_screen.dart';
import 'package:openlauncher_engine/view/layouts/lifted.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';
import 'package:openlauncher_engine/view/node_view.dart';
import 'package:openlauncher_testing/host.dart';
import 'package:openlauncher_testing/packs.dart';

void main() {
  test('overlays open on top, move up when opened again, and close', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final overlays = c.read(overlaysProvider.notifier);
    overlays.open(const OpenOverlay('left', dim: 0.3));
    overlays.open(const OpenOverlay('games', blur: 12));
    expect(
      [for (final open in c.read(overlaysProvider)) open.id],
      ['left', 'games'],
    );
    overlays.open(const OpenOverlay('left'));
    expect(
      [for (final open in c.read(overlaysProvider)) open.id],
      ['games', 'left'],
    );
    overlays.ask(const OpenOverlay('menu', modal: true));
    overlays.opened('menu', const OpenOverlay('menu'));
    expect(c.read(overlaysProvider).last.modal, isTrue);
    overlays.opened('menu', const OpenOverlay('menu'));
    expect(c.read(overlaysProvider).last.modal, isFalse);
    c.read(runtimeVarsProvider.notifier).set('games', openVar, true);
    final service = c.read(overlayServiceProvider);
    service.closeOverlay('games');
    expect(c.read(runtimeVarsProvider)['games']?[openVar], isFalse);
    service.closeOverlay();
    service.closeOverlay();
    expect(c.read(overlaysProvider), isEmpty);
  });

  testWidgets(
    'a sidebar shown is over the screen, with the backdrop its Overlay says',
    (tester) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<WidgetRef> show(Node Function(Node bar) change) async {
        late WidgetRef ref;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              ...launcherOverrides,
              capabilitiesProvider.overrideWithValue(
                FakeDevice([
                  InstalledApp(
                    packageName: 'a',
                    label: 'Alpha',
                    isBanner: true,
                  ),
                  InstalledApp(packageName: 'b', label: 'Beta', isBanner: true),
                ], const []).capabilities,
              ),
              configStoreProvider.overrideWithValue(
                MemoryConfigStore(
                  LauncherConfig(
                    layout: Layout(
                      inbox: 'main',
                      removed: const {'system:settings'},
                      screens: [
                        Screen(
                          id: Layout.homeId,
                          root: Node.layout(
                            id: 'main',
                            mode: LayoutMode.grid,
                            children: [
                              cardOf('system:app/a', id: 'a', x: 3, y: 0),
                              change(
                                sidebarOf('left', 'left').holds(
                                  children: [cardOf('system:app/b', id: 'b')],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ).normalised(),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: Consumer(
                builder: (context, r, _) {
                  ref = r;
                  return const HomeScreen();
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return ref;
      }

      var ref = await show((bar) => bar);
      expect(ref.read(overlaysProvider), isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(ref.read(runtimeVarsProvider)['left']?[openVar], isTrue);
      expect(ref.read(overlaysProvider).single.id, 'left');
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Beta'), findsNWidgets(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(ref.read(overlaysProvider), isEmpty);
      expect(tester.takeException(), isNull);

      ref = await show(
        (bar) => bar.withModule(overlayModule.name, {'blur': 8, 'dim': 20}),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      final open = ref.read(overlaysProvider).single;
      expect((open.id, open.blur, open.dim), ('left', 8.0, 0.2));
      expect(find.byType(BackdropFilter), findsOneWidget);

      ref = await show(
        (bar) => bar.withModule(overlayModule.name, {enabledKey: false}),
      );
      expect(find.text('Beta'), findsNWidgets(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(ref.read(overlaysProvider), isEmpty);
    },
  );

  testWidgets('a folder hovers over the screen, keeps the focus, and Back '
      'closes it', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final platform = FakeDevice([
      InstalledApp(packageName: 'a', label: 'Alpha', isBanner: true),
      InstalledApp(packageName: 'b', label: 'Beta', isBanner: true),
    ], const []);
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          capabilitiesProvider.overrideWithValue(platform.capabilities),
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(
              LauncherConfig(
                layout: Layout(
                  inbox: 'main',
                  removed: const {'system:settings', 'system:app/a'},
                  screens: [
                    Screen(
                      id: Layout.homeId,
                      root: Node.layout(
                        id: 'main',
                        children: [
                          cardOf('games', id: 'f', prefab: folderPrefabId),
                          folderOf(
                            'games',
                            title: 'Games',
                          ).holds(children: [cardOf('system:app/b', id: 'b')]),
                        ],
                      ),
                    ),
                  ],
                ).normalised(),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, r, _) {
              ref = r;
              return const HomeScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final held = find.byWidgetPredicate(
      (widget) =>
          widget is ChildrenLayout && widget.container.id == 'games/content',
    );
    expect(held, findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    final open = ref.read(overlaysProvider).single;
    expect((open.id, open.modal, open.dim), ('games', true, 0.54));
    expect(held, findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(ref.read(overlaysProvider), isEmpty);
    expect(held, findsNothing);
    expect(ref.read(runtimeVarsProvider)['games']?[openVar], isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(held, findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(platform.launched, ['b']);
    expect(held, findsNothing);
    expect(ref.read(overlaysProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('any node can be opened over the screen, from where it is', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...launcherOverrides,
          capabilitiesProvider.overrideWithValue(
            FakeDevice([
              InstalledApp(packageName: 'a', label: 'Alpha', isBanner: true),
            ], const []).capabilities,
          ),
          configStoreProvider.overrideWithValue(
            MemoryConfigStore(
              LauncherConfig(
                layout: Layout(
                  inbox: 'main',
                  removed: const {'system:settings'},
                  screens: [
                    Screen(
                      id: Layout.homeId,
                      root: Node.layout(
                        id: 'main',
                        children: [
                          cardOf('system:app/a', id: 'a', x: 2, y: 1),
                          Node.layout(
                                id: 'menu',
                                children: [cardOf('system:app/a', id: 'a2')],
                              )
                              .copyWith(
                                transform: transformAt(
                                  const Rect.fromLTWH(100, 100, 400, 300),
                                ),
                              )
                              .withModule(overlayModule.name, {'modal': true}),
                        ],
                      ),
                    ),
                  ],
                ).normalised(),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, r, _) {
              ref = r;
              return const HomeScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> run(String address, Map<String, Object?> args) async {
      await ref.read(operationsProvider)[address]!.run(OperationRun(args));
      await tester.pumpAndSettle();
    }

    final card = find.byWidgetPredicate(
      (widget) => widget is NodeView && widget.component.id == 'a',
    );
    final spot = tester.getRect(card.first);
    expect(find.text('Alpha'), findsWidgets);

    await run('launcher://overlay/open', {'of': 'a', 'dim': 50});
    final open = ref.read(overlaysProvider).single;
    expect((open.id, open.dim, open.modal), ('a', 0.5, false));
    expect(find.byType(LiftedSpot), findsOneWidget);
    final lifted = find.descendant(
      of: find.byType(Lifted),
      matching: find.byType(NodeView),
    );
    expect(tester.getRect(lifted.first), spot);
    await run('launcher://overlay/close', {'of': 'a'});
    expect(ref.read(overlaysProvider), isEmpty);
    expect(find.byType(LiftedSpot), findsNothing);

    final menu = find.byWidgetPredicate(
      (widget) => widget is NodeView && widget.component.id == 'menu',
    );
    expect(menu, findsNothing);
    await run('launcher://overlay/open', {'of': 'menu'});
    expect(ref.read(overlaysProvider).single.modal, isTrue);
    expect(tester.getRect(menu), const Rect.fromLTWH(100, 100, 400, 300));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(ref.read(overlaysProvider), isEmpty);
    expect(menu, findsNothing);

    await run('launcher://overlay/open', {'of': 'nowhere'});
    expect(ref.read(overlaysProvider), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
