import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_editor/controls/app_mark.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/editor_mode.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/editing/selection.dart';
import 'package:openlauncher_editor/panels/catalogue.dart';
import 'package:openlauncher_editor/panels/inspector.dart';
import 'package:openlauncher_editor/panels/media_manager.dart';
import 'package:openlauncher_editor/panels/object_tree.dart';
import 'package:openlauncher_editor/panels/pack_manager.dart';
import 'package:openlauncher_editor/stage/history_buttons.dart';
import 'package:openlauncher_editor/stage/layers.dart';
import 'package:openlauncher_editor/stage/prefab_bar.dart';
import 'package:openlauncher_editor/stage/show_hidden.dart';
import 'package:openlauncher_editor/stage/snapping.dart';
import 'package:openlauncher_editor/stage/stage_view.dart';
import 'package:openlauncher_editor/stage/tv_screen.dart';
import 'package:openlauncher_editor/tv/auth.dart';
import 'package:openlauncher_editor/tv/pair_screen.dart';
import 'package:openlauncher_editor/tv/tv_link.dart';

void main() => runApp(
  ProviderScope(
    overrides: [...tvOverrides, ...authOverrides()],
    child: const EditorApp(),
  ),
);

class EditorApp extends StatelessWidget {
  const EditorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'OpenLauncher',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: .fromSeed(seedColor: Colors.indigo, brightness: .dark),
    ),
    home: const AuthGate(child: EditorScreen()),
  );
}

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  static const _wide = 1000.0;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _OutsideText extends SingleActivator {
  const _OutsideText(super.trigger, {super.control, super.shift, super.meta});

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      super.accepts(event, state) &&
      primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() ==
          null;
}

extension on EditorMode {
  String get label => switch (this) {
    EditorMode.edit => 'Edit',
    EditorMode.test => 'Test',
    EditorMode.remote => 'Remote',
  };

  IconData get icon => switch (this) {
    EditorMode.edit => Icons.edit_outlined,
    EditorMode.test => Icons.tv_outlined,
    EditorMode.remote => Icons.settings_remote_outlined,
  };

  String get tooltip => switch (this) {
    EditorMode.edit => 'Move things about and add new ones',
    EditorMode.test =>
      'Use it as on the TV: arrow keys, Enter (hold for the menu), Esc or '
          'Backspace for Back, or tap. What only the TV can do is shown as a '
          'message',
    EditorMode.remote => 'Control the TV from here',
  };
}

enum _Side {
  add('Add', Icons.add),
  objects('Objects', Icons.account_tree_outlined),
  settings('Settings', Icons.tune);

  const _Side(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  bool get _editing => ref.read(editorModeProvider) == EditorMode.edit;

  _Side _left = _Side.add, _under = _Side.add;

  Widget _sides(
    List<_Side> among,
    _Side shown,
    void Function(_Side side) onChanged, {
    required bool picked,
  }) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
        child: SegmentedButton<_Side>(
          showSelectedIcon: false,
          segments: [
            for (final side in among)
              ButtonSegment(
                value: side,
                icon: Icon(side.icon),
                label: Text(
                  side == _Side.settings && picked ? 'Selected' : side.label,
                ),
              ),
          ],
          selected: {shown},
          onSelectionChanged: (chosen) => onChanged(chosen.single),
        ),
      ),
      Expanded(
        child: IndexedStack(
          index: among.indexOf(shown),
          sizing: StackFit.expand,
          children: [
            for (final side in among)
              switch (side) {
                _Side.add => const Catalogue(),
                _Side.objects => const ObjectTree(),
                _Side.settings => const Inspector(),
              },
          ],
        ),
      ),
    ],
  );

  void _choose(EditorMode mode) {
    ref.read(selectionProvider.notifier).clear();
    ref.read(editorModeProvider.notifier).choose(mode);
    if (mode == EditorMode.test) {
      WidgetsBinding.instance.addPostFrameCallback(_focusScreen);
    }
  }

  void _focusScreen(Duration _) {
    if (TvScreen.navigator.currentContext case final context?) {
      if (context.mounted) FocusScope.of(context).nextFocus();
    }
  }

  final _stage = GlobalKey();

  @override
  Widget build(BuildContext context) {
    ref.listen(selectionProvider.select((ids) => ids.isNotEmpty), (_, picked) {
      if (picked) setState(() => _under = _Side.settings);
    });
    ref.listen(editedPrefabProvider, (was, now) {
      if (was != null && now == null) {
        backPrefab(ref, ref.read(prefabTrailProvider).length - 1);
      }
    });
    final surface = Theme.of(context).colorScheme.surfaceContainerLow;
    final roomy = MediaQuery.sizeOf(context).width >= EditorScreen._wide;
    return Scaffold(
      backgroundColor: const Color(0xFF101014),
      appBar: AppBar(
        title: const Row(
          spacing: 10,
          children: [
            AppMark(),
            Flexible(child: Text('OpenLauncher')),
          ],
        ),
        actions: [
          if (_editing)
            IconButtonTheme(
              data: IconButtonThemeData(
                style: roomy
                    ? null
                    : IconButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const HistoryButtons(),
                  const SnapButton(),
                  if (roomy) const ShowHiddenButton(),
                  const LayersButton(),
                  if (roomy) ...const [MediaButton(), PacksButton()],
                  if (!roomy)
                    PopupMenuButton<Future<void> Function(BuildContext)>(
                      tooltip: 'Media and packs',
                      onSelected: (show) => show(context),
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: MediaManager.show,
                          child: ListTile(
                            leading: Icon(MediaManager.icon),
                            title: Text(MediaManager.title),
                          ),
                        ),
                        PopupMenuItem(
                          value: PackManager.show,
                          child: ListTile(
                            leading: Icon(PackManager.icon),
                            title: Text(PackManager.title),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          const SizedBox(width: 8),
          if (roomy)
            SegmentedButton<EditorMode>(
              showSelectedIcon: false,
              segments: [
                for (final mode in EditorMode.values)
                  ButtonSegment(
                    value: mode,
                    icon: Icon(mode.icon),
                    label: Text(mode.label),
                    tooltip: mode.tooltip,
                  ),
              ],
              selected: {ref.watch(editorModeProvider)},
              onSelectionChanged: (chosen) => _choose(chosen.single),
            )
          else
            PopupMenuButton<EditorMode>(
              tooltip: 'Edit, test or control the TV',
              icon: Icon(ref.watch(editorModeProvider).icon),
              onSelected: _choose,
              itemBuilder: (context) => [
                for (final mode in EditorMode.values)
                  PopupMenuItem(
                    value: mode,
                    child: ListTile(
                      leading: Icon(mode.icon),
                      title: Text(mode.label),
                    ),
                  ),
              ],
            ),
          SizedBox(width: roomy ? 12 : 4),
        ],
      ),
      body: CallbackShortcuts(
        bindings: {
          if (ref.read(editorModeProvider) == EditorMode.test)
            for (final key in const [
              LogicalKeyboardKey.escape,
              LogicalKeyboardKey.backspace,
            ])
              _OutsideText(key): () =>
                  TvScreen.navigator.currentState?.maybePop(),
          if (_editing) ...{
            const _OutsideText(LogicalKeyboardKey.delete): () =>
                removeSelected(context, ref),
            for (final (key, shift, back) in const [
              (LogicalKeyboardKey.keyZ, false, true),
              (LogicalKeyboardKey.keyZ, true, false),
              (LogicalKeyboardKey.keyY, false, false),
            ]) ...{
              _OutsideText(key, control: true, shift: shift): () =>
                  stepHistory(context, ref, back: back),
              _OutsideText(key, meta: true, shift: shift): () =>
                  stepHistory(context, ref, back: back),
            },
            const SingleActivator(LogicalKeyboardKey.escape): ref
                .read(selectionProvider.notifier)
                .clear,
          },
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= EditorScreen._wide;
            final picked = ref.watch(
              selectionProvider.select((ids) => ids.isNotEmpty),
            );
            final stage = Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                alignment: Alignment.topCenter,
                child: AspectRatio(
                  aspectRatio: TvScreen.size.aspectRatio,
                  child: FittedBox(
                    child: Stage(key: _stage, editing: _editing),
                  ),
                ),
              ),
            );
            final screen = Column(
              children: [
                const PrefabBar(),
                Expanded(child: stage),
              ],
            );
            Widget side(Widget child) => Material(color: surface, child: child);
            if (!_editing) return screen;
            return wide
                ? Row(
                    children: [
                      SizedBox(
                        width: 316,
                        child: side(
                          _sides(
                            const [_Side.add, _Side.objects],
                            _left,
                            (side) => setState(() => _left = side),
                            picked: picked,
                          ),
                        ),
                      ),
                      Expanded(child: screen),
                      SizedBox(width: 300, child: side(const Inspector())),
                    ],
                  )
                : Column(
                    children: [
                      const PrefabBar(),
                      stage,
                      Expanded(
                        child: side(
                          _sides(
                            _Side.values,
                            _under,
                            (side) => setState(() => _under = side),
                            picked: picked,
                          ),
                        ),
                      ),
                    ],
                  );
          },
        ),
      ),
    );
  }
}
