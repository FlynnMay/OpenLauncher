import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/device/device_area.dart';
import 'package:openlauncher_engine/areas/overlays/docked_node.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_layer.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_service.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_state.dart';
import 'package:openlauncher_engine/areas/screens/screen_service.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/areas/screens/screen_tree.dart';
import 'package:openlauncher_engine/areas/screens/settings_screen.dart';
import 'package:openlauncher_engine/areas/wallpaper/wallpaper_background.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/view/focus/focus_navigation.dart';
import 'package:openlauncher_engine/view/focus/focus_view.dart';
import 'package:openlauncher_engine/view/geometry.dart';
import 'package:openlauncher_engine/view/layouts/lifted.dart';
import 'package:openlauncher_engine/view/module_views/layout_view.dart';
import 'package:openlauncher_engine/view/module_views/scroll_bars.dart';
import 'package:openlauncher_engine/view/module_views/scroll_view.dart';
import 'package:openlauncher_engine/view/node_view.dart';

final _homeFocusProvider = Provider((ref) {
  final node = FocusScopeNode(debugLabel: 'home');
  ref.onDispose(node.dispose);
  return node;
});

final _dockKeysProvider = Provider((ref) => <String, GlobalKey>{});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const _padding = EdgeInsets.symmetric(horizontal: 48, vertical: 27);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(layoutViewProvider);
    final nodes = ref.watch(nodeShapesProvider).value ?? const <Node>[];
    final overlays = ref.watch(overlaysProvider);
    final current = ref.watch(currentScreenProvider);
    final keys = ref.watch(_dockKeysProvider);
    final held = context.dependOnInheritedWidgetOfExactType<DockHold>()?.ids;
    void shut(OpenOverlay overlay) =>
        ref.read(overlayServiceProvider).closeOverlay(overlay.id);

    final home = ref.watch(_homeFocusProvider);
    ref.listen(overlaysProvider, (before, now) {
      for (final gone in before ?? const <OpenOverlay>[]) {
        if (!gone.modal || now.any((open) => open.id == gone.id)) continue;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final opener = gone.opener;
          if (opener != null &&
              opener.context != null &&
              opener.canRequestFocus) {
            opener.requestFocus();
          } else if (home.context != null && !now.any((open) => open.modal)) {
            home.requestFocus();
          }
        });
      }
    });
    Widget docked(Node container) => KeyedSubtree(
      key: keys.putIfAbsent(container.id, GlobalKey.new),
      child: DockedNode(container: container),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) {
        if (overlays.where((open) => open.modal).lastOrNull case final top?) {
          shut(top);
        } else {
          ref.read(screenServiceProvider).back();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: DockHost(
          child: TileTraversal(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const WallpaperBackground(),
                ...layout.when(
                  skipLoadingOnReload: true,
                  loading: () => const [
                    Center(child: CircularProgressIndicator()),
                  ],
                  error: (error, _) => [
                    Center(
                      child: Padding(
                        padding: _padding,
                        child: Text('Could not load apps: $error'),
                      ),
                    ),
                  ],
                  data: (layout) {
                    final focus = FirstFocus();
                    final root = (current ?? layout.start).root;
                    final over = {for (final open in overlays) open.id};
                    final empty = root.children.every(
                      (child) =>
                          child.isOverlay || child.isContainer && child.isEmpty,
                    );
                    final screen = [
                      if (!empty)
                        _scrolling(
                          root,
                          Padding(
                            padding: EdgeInsets.all(root.box.padding ?? 0),
                            child: ChildrenLayout(
                              container: root,
                              tile: (entry) =>
                                  NodeView(component: entry, focus: focus),
                            ),
                          ),
                        )
                      else
                        const Center(child: Text('Nothing here yet')),
                      for (final node in root.all)
                        if (!over.contains(node.id))
                          if (node.isDocked)
                            docked(node)
                          else if (node.isOverlay &&
                              (held?.contains(node.id) ?? false))
                            _Placed(node: node),
                      Positioned(
                        top: _padding.top,
                        right: _padding.right,
                        child: _Header(
                          settingsPlaced: _hasSettings(layout, nodes),
                        ),
                      ),
                    ];

                    List<Widget> shown(OpenOverlay overlay) {
                      final node = root.all
                          .where((node) => node.id == overlay.id)
                          .firstOrNull;
                      if (node == null) return const [];
                      return [
                        if (overlay.blur > 0 || overlay.dim > 0)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ClipRect(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: overlay.blur,
                                    sigmaY: overlay.blur,
                                  ),
                                  child: ColoredBox(
                                    color: Colors.black.withValues(
                                      alpha: overlay.dim,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (overlay.modal)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => shut(overlay),
                            ),
                          ),
                        if (node.isDocked)
                          docked(node)
                        else if (node.isOverlay)
                          _Placed(node: node)
                        else
                          Lifted(
                            id: node.id,
                            child: NodeView(component: node, lifted: true),
                          ),
                      ];
                    }

                    return [
                      Positioned.fill(
                        child: FocusScope(
                          node: home,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ...screen,
                              for (final overlay in overlays)
                                if (!overlay.modal) ...shown(overlay),
                            ],
                          ),
                        ),
                      ),
                      for (final overlay in overlays)
                        if (overlay.modal)
                          Positioned.fill(
                            key: ValueKey('overlay ${overlay.id}'),
                            child: _Held(
                              child: Stack(
                                fit: StackFit.expand,
                                children: shown(overlay),
                              ),
                            ),
                          ),
                    ];
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _scrolling(Node root, Widget child) => ScrollBars.over(
    root,
    root.scroll,
    root.scrollsDown ? ScreenScrollView(child: child) : child,
  );

  static bool _hasSettings(Layout layout, List<Node> nodes) {
    final opening = {
      for (final node in nodes)
        if (node.actions.values.any((action) => action.operation == _settings))
          node.id,
    };
    return layout.items.any((item) => item.handed.any(opening.contains));
  }

  static const _settings = 'launcher://settings/open';
}

class _Placed extends StatefulWidget {
  const _Placed({required this.node});

  final Node node;

  @override
  State<_Placed> createState() => _PlacedState();
}

class _PlacedState extends State<_Placed> {
  final _first = FirstFocus();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, screen) => Stack(
      children: [
        Positioned.fromRect(
          rect: widget.node.transform.rectIn(screen.biggest),
          child: NodeView(component: widget.node, screen: true, focus: _first),
        ),
      ],
    ),
  );
}

class _Held extends StatefulWidget {
  const _Held({required this.child});

  final Widget child;

  @override
  State<_Held> createState() => _HeldState();
}

class _HeldState extends State<_Held> {
  final _scope = FocusScopeNode(debugLabel: 'modal overlay');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_scope.hasFocus) _scope.requestFocus();
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FocusScope(node: _scope, autofocus: true, child: widget.child);
}

class _Header extends ConsumerWidget {
  const _Header({required this.settingsPlaced});

  final bool settingsPlaced;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (ref.watch(accessProvider(Access.homeButton)).value == false)
          _HeaderButton(
            icon: Icons.home_outlined,
            label: 'Set as Home',
            onPressed: () => SettingsScreen.show(context),
          ),
        if (!settingsPlaced)
          _HeaderButton(
            icon: Icons.settings_outlined,
            label: 'Settings',
            onPressed: () => SettingsScreen.show(context),
          ),
      ],
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(foregroundColor: Colors.white70),
    );
  }
}
