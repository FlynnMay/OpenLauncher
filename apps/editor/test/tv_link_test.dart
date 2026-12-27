import 'dart:async';

import 'package:flutter/material.dart' hide Action, Step;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_editor/editing/editor_mode.dart';
import 'package:openlauncher_editor/stage/stage_view.dart';
import 'package:openlauncher_editor/tv/tv_link.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/areas/now_playing/now_playing_area.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_testing/fake_tv.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

class _Tv extends HostClient {
  final sent = <String>[];

  @override
  Future<int> runEdit(Map<String, Object?> edit, {int? basedOn}) async {
    sent.add(describeEdit(Edit.fromJson(edit)));
    return 0;
  }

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

HostPage _state() => HostPage(
  nodes: [
    _entity,
    thing(
      id: 'system:device',
      category: 'device',
      label: 'Device',
      actions: {
        'access': Action(operation: 'os://device/access', args: {'access': []}),
      },
    ),
  ],
  config: LauncherConfig(layout: homeLayout(['system:app/a'])),
  visuals: const [],
);

void main() {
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
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith((ref) => Stream.value(_state())),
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
    expect(find.text('Alpha'), findsNWidgets(2));

    final layout = ref.read(configProvider).value!.layout;
    final card = layout.items.firstWhere(
      (item) => item.handed.contains('system:app/a'),
    );
    await ref
        .read(hostLinkProvider)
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
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith((ref) => Stream.value(_state())),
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
      final states = StreamController<HostPage>();
      final container = ProviderContainer(
        overrides: [
          ...tvOverrides,
          systemContents,
          hostClientProvider.overrideWithValue(_Tv()),
          hostPageProvider.overrideWith((ref) => states.stream),
        ],
      );
      addTearDown(container.dispose);
      container.listen(nowPlayingProvider, (_, _) {});

      states.add(_state());
      await pumpEventQueue();
      expect(container.read(nowPlayingProvider), isNull);

      states.add(
        HostPage(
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
      expect(container.read(nowPlayingProvider)?.title, 'Song');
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
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith((ref) => Stream.value(_state())),
        ],
      );
      addTearDown(container.dispose);
      container.listen(nodesProvider, (_, _) {});
      final actions = container.read(actionRunnerProvider);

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
      await actions.run(const Step('os://apps/launch', args: {'package': 'a'}));
      await actions.run(const Step('launcher://updates/check'));
      expect(tv.sent.skip(2), [
        '{do: os://apps/launch, with: {package: a}}',
        '{do: launcher://updates/check}',
      ]);
      tv.sent.removeRange(2, 4);
      expect(actions.run(const Step('access')), throwsA(isA<ImproperStep>()));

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
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith((ref) => Stream.value(_state())),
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
        hostClientProvider.overrideWithValue(_Tv()),
        hostPageProvider.overrideWith(
          (ref) => Stream.value(
            HostPage(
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
    expect(
      await container.read(accessProvider(Access.notifications).future),
      isTrue,
    );
  });
}
