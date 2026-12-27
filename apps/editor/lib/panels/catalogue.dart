import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/picture_tile.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/dragging.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/editing/prefab_mode.dart';
import 'package:openlauncher_editor/panels/object_tree.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';
import 'package:openlauncher_engine/view/widgets/node_thumbnail.dart';

class Catalogue extends ConsumerStatefulWidget {
  const Catalogue({super.key});

  @override
  ConsumerState<Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends ConsumerState<Catalogue> {
  String _query = '';

  static const _memory = ValueKey('catalogue closed');

  late final Set<String> _closed = {
    ...?PageStorage.maybeOf(context)?.readState(context, identifier: _memory)
        as Set<String>?,
  };

  void _toggle(String heading) {
    setState(() {
      if (!_closed.remove(heading)) _closed.add(heading);
    });
    PageStorage.maybeOf(context)
        ?.writeState(context, {..._closed}, identifier: _memory);
  }

  List<_Group> _groups(LauncherConfig config) {
    final open = ref.watch(editedPrefabProvider);
    final layout = ref.watch(editedLayoutProvider) ?? config.layout;
    final visuals = ref.watch(hostPageProvider).value?.visuals ?? const [];
    final prefabs = ref.watch(prefabsProvider);
    final counts = placedCounts(config.layout);
    final all = [
      for (final node in ref.watch(nodesProvider).value ?? const <Node>[])
        if (cardFor(prefabs, node.category) != null) node,
    ];
    final own = {for (final node in config.nodes) node.id};
    String? packOf(String id) => switch (id.indexOf(':')) {
      -1 => null,
      final at => id.substring(0, at),
    };
    final packs = ref.watch(packsProvider).value ?? const Packs();
    final categories = packs.categories;
    final packNames = {for (final pack in packs.all) pack.id: pack.name};
    _Offer? prefabOffer(Prefab prefab) =>
        open != null && holdsPrefab(prefab.id, open.id, prefabs)
        ? null
        : _Offer(
            Dragged(
              item: Node(
                id: layout.itemIdFor(prefab.name),
                prefab: prefab.id,
              ).sized(prefab.root.w, prefab.root.h),
              label: prefab.name,
              picture: const SymbolArt(prefabIcon),
            ),
            prefab: prefab,
          );
    _Offer? dockedOffer(Prefab prefab) {
      if (open != null) return null;
      final card = prefabs[prefab.card];
      if (card == null) {
        return _Offer(
          Dragged.docking(
            label: prefab.name,
            picture: const SymbolArt(Icons.view_sidebar_outlined),
            docks: prefab,
          ),
          prefab: prefab,
        );
      }
      final opens = dockedInstance(
        prefab,
        layout.containerIdFor(prefab.name, 'layout'),
      );
      final item = card.instance(opens.id, id: layout.itemIdFor(prefab.name));
      if (item == null) return null;
      return _Offer(
        Dragged(
          item: item,
          opens: opens.copyWith(name: prefab.name),
          label: prefab.name,
          picture: const SymbolArt(Icons.create_new_folder_outlined),
        ),
        prefab: prefab,
      );
    }

    _Offer? offerOf(Prefab prefab) =>
        prefab.card != null || prefab.root.edge != null
        ? dockedOffer(prefab)
        : prefabOffer(prefab);
    _Offer? node(Node node) => switch (instanceFor(
      node.id,
      node.category,
      node.deviceName,
      layout,
      prefabs,
    )) {
      final item? => _Offer(
        Dragged(
          item: item,
          label: node.name,
          picture: NodeThumbnail(node: node, padding: 4),
        ),
        backed: !NodeThumbnail.isBare(node),
        count: counts[node.id] ?? 0,
      ),
      null => null,
    };
    List<_Offer> nodes(Iterable<Node> which) {
      final offers = [for (final one in which) ?node(one)];
      return [
        ...offers.where((offer) => offer.count == 0),
        ...offers.where((offer) => offer.count != 0),
      ];
    }

    _Group packGroup(String pack) {
      final made = [
        for (final node in all)
          if (!own.contains(node.id) && packOf(node.id) == pack) node,
      ];
      final sizes = <String, int>{};
      for (final node in made) {
        sizes[node.category] = (sizes[node.category] ?? 0) + 1;
      }
      final mine = [
        for (final prefab in prefabs.values)
          if (packOf(prefab.id) == pack) prefab,
      ];
      return _Group(packNames[pack] ?? pack, const [], [
        _Group('Prefabs', [for (final prefab in mine) ?offerOf(prefab)]),
        _Group(
          'Entities',
          nodes(made.where((node) => sizes[node.category] == 1)),
        ),
        for (final MapEntry(key: category, value: size) in sizes.entries)
          if (size > 1)
            _Group(
              categories[category] ?? category,
              nodes(made.where((node) => node.category == category)),
            ),
      ]);
    }

    return [
      _Group('Primitives', [
        _Offer(
          Dragged(
            item: Node(id: layout.itemIdFor('empty')).sized(6, 3),
            label: 'Empty',
            picture: const SymbolArt(Icons.check_box_outline_blank),
          ),
        ),
        for (final visual in visuals)
          _Offer(
            Dragged(
              item: Node(
                id: layout.itemIdFor(visual.module),
                modules: {visual.module: visual.values},
              ).sized(visual.w, visual.h),
              label: visual.label,
              picture: const SymbolArt(Icons.widgets_outlined),
            ),
          ),
      ]),
      for (final pack in {
        for (final prefab in prefabs.values) ?packOf(prefab.id),
        for (final node in all)
          if (!own.contains(node.id)) ?packOf(node.id),
      })
        packGroup(pack),
      _Group('User prefabs', [
        for (final container in config.layout.all)
          if (prefabs[prefabs[container.prefab]?.card]?.instance(
                container.id,
                id: layout.itemIdFor(
                  container.name.isEmpty ? 'layout' : container.name,
                ),
              )
              case final card?)
            _Offer(
              Dragged(
                item: card,
                label: containerName(container),
                picture: const SymbolArt(Icons.folder_outlined),
              ),
            ),
        for (final prefab in prefabs.values)
          if (packOf(prefab.id) == null) ?offerOf(prefab),
        ...nodes(
          all.where((node) => own.contains(node.id) || packOf(node.id) == null),
        ),
      ]),
    ];
  }

  List<Widget> _slivers(
    _Group group,
    String query,
    Drop inbox, {
    String path = '',
    int depth = 0,
  }) {
    final key = path.isEmpty ? group.title : '$path/${group.title}';
    final open = query.isNotEmpty || !_closed.contains(key);
    return [
      SliverToBoxAdapter(
        child: SectionHeader(
          group.title,
          open: open,
          depth: depth,
          onTap: query.isEmpty ? () => _toggle(key) : null,
        ),
      ),
      if (open && group.offers.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          sliver: SliverGrid(
            gridDelegate: pictureTileGrid,
            delegate: SliverChildListDelegate([
              for (final offer in group.offers)
                _OfferTile(
                  offer,
                  onOpen: switch (offer.prefab) {
                    null => null,
                    final prefab => () => openPrefab(ref, prefab.id),
                  },
                  onTap: () => switch (offer.dragged.docks) {
                    final template? => dockPrefabSomewhere(
                      context,
                      ref,
                      template,
                    ),
                    null => placeDragged(context, ref, offer.dragged, inbox),
                  },
                ),
            ]),
          ),
        ),
      if (open)
        for (final inner in group.groups)
          ..._slivers(inner, query, inbox, path: key, depth: depth + 1),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final config = ref.watch(configProvider).value;
    if (config == null) return const SizedBox.shrink();
    final layout = ref.watch(editedLayoutProvider) ?? config.layout;
    final groups = [
      for (final group in _groups(config)) ?group.matching(query),
    ];
    final inbox = Drop(layout.inbox);
    return DragTarget<Dragged>(
      onWillAcceptWithDetails: (details) => details.data.placed,
      onAcceptWithDetails: (details) =>
          removeDragged(context, ref, details.data),
      builder: (context, taking, _) => Stack(
        fit: StackFit.expand,
        children: [
          CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(12),
                sliver: SliverToBoxAdapter(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                      filled: true,
                      border: OutlineInputBorder(borderSide: BorderSide.none),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
              ),
              for (final group in groups) ..._slivers(group, query, inbox),
              const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
            ],
          ),
          if (taking.isNotEmpty)
            ColoredBox(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.92),
              child: Center(
                child: Text(
                  'Drop here to remove',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Group {
  const _Group(this.title, [this.offers = const [], this.groups = const []]);

  final String title;
  final List<_Offer> offers;
  final List<_Group> groups;

  _Group? matching(String query) {
    final offers = [
      for (final offer in this.offers)
        if (offer.dragged.label.toLowerCase().contains(query)) offer,
    ];
    final groups = [for (final group in this.groups) ?group.matching(query)];
    return offers.isEmpty && groups.isEmpty
        ? null
        : _Group(title, offers, groups);
  }
}

class _Offer {
  const _Offer(
    this.dragged, {
    this.backed = false,
    this.count = 0,
    this.prefab,
  });

  final Dragged dragged;

  final Prefab? prefab;

  final bool backed;

  final int count;
}

class _OfferTile extends StatelessWidget {
  const _OfferTile(this.offer, {required this.onTap, this.onOpen});

  final _Offer offer;
  final VoidCallback onTap;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final label = offer.dragged.label;
    return DragHandle(
      data: offer.dragged,
      child: PictureTile(
        label: label,
        picture: offer.dragged.picture,
        backed: offer.backed,
        badge: switch (offer.count) {
          0 => null,
          1 => 'on TV',
          final count => '×$count',
        },
        tooltip: offer.count == 0 ? label : '$label (on the TV)',
        onTap: onTap,
        corner: onOpen == null
            ? null
            : IconButton.filledTonal(
                tooltip: 'Open $label',
                visualDensity: VisualDensity.compact,
                iconSize: 14,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 24,
                ),
                padding: EdgeInsets.zero,
                onPressed: onOpen,
                icon: const Icon(Icons.edit_outlined),
              ),
      ),
    );
  }
}
