import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/kernel/document.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';

class LayoutService {
  LayoutService(this._ref);

  final Ref _ref;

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

  Future<void> _change(Document document, void Function(Document doc) how) =>
      _ref.read(hostLinkProvider).change(document, how);

  Iterable<Node> _cardsOf(Screen screen, String what) => screen.root.all.where(
    (node) => !node.isContainer && node.handed.contains(what),
  );

  String _defaultContainer(Layout layout, Screen screen) =>
      _holds(screen, layout.inbox) ? layout.inbox : screen.root.id;

  bool _holds(Screen screen, String? id) =>
      screen.root.containers.any((container) => container.id == id);
}

final layoutServiceProvider = Provider<LayoutService>(LayoutService.new);
