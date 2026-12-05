import 'dart:async';

import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher/core/access/access.dart';
import 'package:openlauncher/core/actions/actions.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/components/components.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/editor/editing/editing.dart';
import 'package:openlauncher/editor/stage/stage.dart';
import 'package:openlauncher/editor/tv/tv.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher_domain/edits/edits.dart';

import '../support/fake_tv.dart';
import '../support/packs.dart';
import '../support/things.dart';

class _Tv extends TvApi {
  final sent = <String>[];

  @override
  Future<int> runEdit(Map<String, Object?> edit, {int? basedOn}) async {
    sent.add(describeEdit(Edit.fromJson(edit)));
    return 0;
  }

  /// What the TV says of an action, by its name.
  final answers = <String, String>{};

  @override
  Future<String?> step(Step step) async {
    sent.add('${step.toJson()}');
    return answers[step.name];
  }
}

final _entity = thing(
  id: 'system:app/a',
  category: appCategory,
  label: 'Alpha',
  data: {'package': 'a'},
  actions: {
    'open': Action(
      operation: 'os://apps/launch',
      bound: {'package': '{{self.package}}'},
      label: 'Open',
    ),
    'uninstall': Action(
      operation: 'os://apps/uninstall',
      bound: {'package': '{{self.package}}'},
      label: 'Uninstall',
    ),
  },
);

TvState _state() => TvState(
  nodes: [
    _entity,
    thing(
      id: 'system:device',
      category: 'device',
      label: 'Device',
      actions: {
        'access': Action(operation: 'os://access/change', args: {'access': []}),
      },
    ),
  ],
  config: LauncherConfig(layout: homeLayout(['system:app/a'])),
  visuals: const [],
);

void main() {
  test('the page reads the TV\'s config and does not save its own', () async {
    final store = TvConfigStore(Future.value(_state()));
    final config = await store.load();
    expect(config.layout.toJson(), _state().config.layout.toJson());
    expect(store.save(config), throwsStateError);
  });

  testWidgets('the launcher runs on what the TV sends, and edits go back', (
    tester,
  ) async {
    final tv = _Tv();
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...tvOverrides,
          systemContents,
          tvApiProvider.overrideWithValue(tv),
          tvStateProvider.overrideWith((ref) => Stream.value(_state())),
        ],
        child: MaterialApp(
          home: FittedBox(
            child: Consumer(
              builder: (context, r, _) {
                ref = r;
                return const Stage(editing: true);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The launcher's own home screen, drawing the TV's entity: with no
    // picture, its name is on it as well as under it.
    expect(find.text('Alpha'), findsNWidgets(2));

    // An edit made here reaches the TV as it is.
    final layout = ref.read(configProvider).value!.layout;
    final card = layout.items.firstWhere(
      (item) => item.handed.contains('system:app/a'),
    );
    await ref
        .read(commandsProvider)
        .run(
          Edit([
            SliceEdit(NodeAddress(card.id), const [RemoveNode()]),
          ]),
        );
    await tester.pumpAndSettle();
    expect(tv.sent, ['edit']);
  });

  testWidgets('an entity pressed here is opened on the TV', (tester) async {
    final tv = _Tv();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...tvOverrides,
          systemContents,
          tvApiProvider.overrideWithValue(tv),
          tvStateProvider.overrideWith((ref) => Stream.value(_state())),
        ],
        child: const MaterialApp(home: FittedBox(child: Stage(editing: false))),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Alpha').last);
    await tester.pumpAndSettle();
    expect(tv.sent, ['{do: open, node: system:app/a}']);
  });

  test(
    'what plays on the TV is what the launcher here says is playing',
    () async {
      final states = StreamController<TvState>();
      final container = ProviderContainer(
        overrides: [
          ...tvOverrides,
          systemContents,
          tvApiProvider.overrideWithValue(_Tv()),
          tvStateProvider.overrideWith((ref) => states.stream),
        ],
      );
      addTearDown(container.dispose);
      container.listen(nowPlayingProvider, (_, _) {});

      states.add(_state());
      await pumpEventQueue();
      expect(container.read(nowPlayingProvider).value, isNull);

      states.add(
        TvState(
          nodes: [_entity],
          config: LauncherConfig(layout: homeLayout(['system:app/a'])),
          visuals: const [],
          nowPlaying: NowPlaying(
            packageName: 'a',
            appLabel: 'A',
            title: 'Song',
            playing: true,
          ),
        ),
      );
      await pumpEventQueue();
      expect(container.read(nowPlayingProvider).value?.title, 'Song');
    },
  );

  test(
    'what the TV itself does is sent to it, the rest is done here',
    () async {
      final tv = _Tv()..answers['uninstall'] = 'Asked on the TV.';
      final container = ProviderContainer(
        overrides: [
          ...tvOverrides,
          systemContents,
          tvApiProvider.overrideWithValue(tv),
          tvStateProvider.overrideWith((ref) => Stream.value(_state())),
        ],
      );
      addTearDown(container.dispose);
      // As the screen does: nothing is read from the TV for no one.
      container.listen(nodesProvider, (_, _) {});
      final actions = container.read(actionRunnerProvider);

      // The TV is sent the step as written, entity and all.
      expect(
        await actions.run(const Step('uninstall', node: 'system:app/a')),
        'Asked on the TV.',
      );
      await actions.run(
        const Step(
          'access',
          node: 'system:device',
          args: {'access': 'homeButton'},
        ),
      );
      expect(tv.sent, [
        '{do: uninstall, node: system:app/a}',
        '{do: access, node: system:device, with: {access: homeButton}}',
      ]);
      // So is an address the TV answers, and the TV's own updater.
      await actions.run(const Step('os://apps/launch', args: {'package': 'a'}));
      await actions.run(const Step('launcher://updates/check'));
      expect(tv.sent.skip(2), [
        '{do: os://apps/launch, with: {package: a}}',
        '{do: launcher://updates/check}',
      ]);
      tv.sent.removeRange(2, 4);
      // One that names no entity is declined here and never sent.
      expect(actions.run(const Step('access')), throwsA(isA<ImproperStep>()));

      // Setting a variable is the page's own business.
      await actions.run(
        const Step(
          'launcher://variables/set',
          args: {'of': 'x', 'var': 'on', 'value': 2},
        ),
      );
      expect(tv.sent, hasLength(2));
    },
  );

  group('where a step goes depends on the mode', () {
    late _Tv tv;
    late ProviderContainer container;

    setUp(() {
      tv = _Tv();
      container = ProviderContainer(
        overrides: [
          ...tvOverrides,
          systemContents,
          tvApiProvider.overrideWithValue(tv),
          tvStateProvider.overrideWith((ref) => Stream.value(_state())),
        ],
      );
      addTearDown(container.dispose);
      container.listen(nodesProvider, (_, _) {});
    });

    Future<String?> run(Step step) =>
        container.read(actionRunnerProvider).run(step);

    test('testing says what only the TV could do and sends nothing', () async {
      container.read(editorModeProvider.notifier).choose(EditorMode.test);
      expect(
        await run(const Step('os://apps/launch', args: {'package': 'a'})),
        'Test: would open an app (package: a)',
      );
      expect(
        await run(const Step('launcher://updates/check')),
        'Test: would check for an update of the launcher',
      );
      expect(tv.sent, isEmpty);
    });

    test('remote sends every step to the TV', () async {
      container.read(editorModeProvider.notifier).choose(EditorMode.remote);
      await run(const Step('os://apps/launch', args: {'package': 'a'}));
      await run(
        const Step(
          'launcher://variables/set',
          args: {'of': 'x', 'var': 'on', 'value': 2},
        ),
      );
      expect(tv.sent, [
        '{do: os://apps/launch, with: {package: a}}',
        '{do: launcher://variables/set, with: {of: x, var: on, value: 2}}',
      ]);
    });
  });

  test('what the TV allows is what the TV says', () async {
    final container = ProviderContainer(
      overrides: [
        ...tvOverrides,
        systemContents,
        tvApiProvider.overrideWithValue(_Tv()),
        tvStateProvider.overrideWith(
          (ref) => Stream.value(
            TvState(
              nodes: [_entity],
              config: LauncherConfig(layout: homeLayout(['system:app/a'])),
              visuals: const [],
              access: const {Access.homeButton: false},
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    for (final access in Access.values) {
      container.listen(accessProvider(access), (_, _) {});
    }
    expect(
      await container.read(accessProvider(Access.homeButton).future),
      isFalse,
    );
    // Allowed unless the TV says not.
    expect(
      await container.read(accessProvider(Access.notifications).future),
      isTrue,
    );
  });
}
