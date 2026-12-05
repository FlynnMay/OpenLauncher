import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/nodes/nodes.dart';
import 'package:openlauncher/core/prefabs/prefabs.dart';
import 'package:openlauncher_domain/edits/edits.dart';

/// What is on a screen.
class LayoutService {
  LayoutService(this._ref);

  final Ref _ref;

  /// Puts [what] (an entity id) in container [to] on [screen], else in the
  /// inbox. Returns a message for the user, or null if there was nothing to do.
  Future<String?> add({
    required String screen,
    required String what,
    String? to,
  }) async {
    final nodes = await _ref.read(nodesProvider.future);
    final node = nodes.byId(what);
    final document = await _ref.read(documentProvider.future);
    final layout = document.layout;
    final target = layout.screen(screen);
    if (node == null || target == null) return null;
    final container = to ?? _defaultContainer(layout, target);
    if (!_holds(target, container)) {
      return 'There is no layout "$container" there.';
    }
    final item = instanceFor(
      node.id,
      node.category,
      node.deviceName,
      layout,
      _ref.read(prefabsProvider),
    );
    if (item == null) return '${node.name} has no card to show it.';
    await _change(document, (doc) => doc.node(container).paste(NodeClip(item)));
    return '${node.name} was added.';
  }

  /// Takes every instance of [what] (an entity id) off [screen], or off every
  /// screen if it is null.
  Future<String?> remove({required String what, String? screen}) async {
    final nodes = await _ref.read(nodesProvider.future);
    final document = await _ref.read(documentProvider.future);
    final layout = document.layout;
    final cards = [
      for (final one in layout.screens)
        if (screen == null || one.id == screen) ..._cardsOf(one, what),
    ];
    await _change(document, (doc) {
      for (final card in cards) {
        doc.node(card.id).remove();
      }
      doc.setRemoved({...layout.removed, what});
    });
    final label = nodes.byId(what)?.name ?? what;
    return '$label was removed. Add it again from the web page.';
  }

  /// Done as the launcher's own edit, so it is logged and shown to editors.
  Future<void> _change(Document document, void Function(Document doc) how) =>
      _ref.read(commandsProvider).change(document, how);

  /// The cards on [screen] that show [what].
  Iterable<Node> _cardsOf(Screen screen, String what) => screen.root.all.where(
    (node) => !node.isContainer && node.handed.contains(what),
  );

  String _defaultContainer(Layout layout, Screen screen) =>
      _holds(screen, layout.inbox) ? layout.inbox : screen.root.id;

  bool _holds(Screen screen, String? id) =>
      screen.root.containers.any((container) => container.id == id);
}

final layoutServiceProvider = Provider<LayoutService>(LayoutService.new);
