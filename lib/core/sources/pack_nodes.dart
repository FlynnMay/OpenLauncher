import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/packs/pack_secrets.dart';
import 'package:openlauncher/core/packs/pack_store.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/sources/pack_values.dart';
import 'package:openlauncher/core/sources/source_rows.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_domain/packs/generator.dart';
import 'package:openlauncher_domain/sources/source.dart';

final packNodesProvider = AsyncNotifierProvider<PackNodes, List<Node>>(
  PackNodes.new,
);

class PackNodes extends AsyncNotifier<List<Node>> {
  @override
  Future<List<Node>> build() async {
    final made = await _made();
    final before = state.value;
    return before != null && sameNodes(before, made) ? before : made;
  }

  Future<List<Node>> _made() async {
    final List<Pack> packs;
    try {
      packs = (await ref.watch(packsProvider.future)).all;
    } on Object {
      return const [];
    }
    if (!ref.mounted) return const [];
    final picture = ref.watch(packPictureProvider);
    final settings = ref.watch(packValuesProvider);
    final packGenerators = [for (final pack in packs) ..._generatorsOf(pack)];
    final asked = {
      for (final packGenerator in packGenerators)
        packGenerator.key: packGenerator.source.askedWith(
          const {},
          settings[packGenerator.pack.id] ?? const {},
        ),
    };
    final rows = {
      for (final packGenerator in packGenerators)
        packGenerator.key: _rowsOfGenerator(
          ref,
          packGenerator,
          asked[packGenerator.key],
        ),
    };
    final made = <Node>[];
    for (final pack in packs) {
      final nodes = [
        ...pack.nodes,
        ...await _madeBy(pack, rows, asked, settings[pack.id]),
      ];
      final own = nodes.where((node) => node.id.startsWith('${pack.id}:'));
      for (final node in own) {
        final fed = _fed(node, pack.id, pack.sources);
        made.add(await _pictured(fed, picture));
      }
    }
    return made;
  }

  Future<List<Node>> _madeBy(
    Pack pack,
    Map<String, Future<List<Object?>>> rows,
    Map<String, AskedSource?> asked,
    Map<String, Object?>? settings,
  ) async {
    final made = <Node>[];
    for (final packGenerator in _generatorsOf(pack)) {
      final generatorRows = await rows[packGenerator.key]!;
      await Future<void>.delayed(Duration.zero);
      made.addAll(
        packGenerator.generator.nodesFrom(
          generatorRows,
          settings: settings ?? const {},
          params: asked[packGenerator.key]?.params ?? const {},
        ),
      );
    }
    return made;
  }

  Future<List<Object?>> _rowsOfGenerator(
    Ref ref,
    _PackGenerator packGenerator,
    AskedSource? asked,
  ) {
    final settings = ref.watch(packValuesProvider)[packGenerator.pack.id];
    final cannotAsk =
        asked == null ||
        !packGenerator.source.answeredHere &&
            _isNotSetUp(ref, packGenerator.pack, settings);
    return cannotAsk
        ? Future.value(const [])
        : _rows(ref, (id: packGenerator.sourceId, source: asked.request));
  }

  bool _isNotSetUp(Ref ref, Pack pack, Map<String, Object?>? settings) {
    final Map<String, String> secrets = pack.hasSecrets
        ? (ref.watch(packSecretsProvider).value?[pack.id] ?? const {})
        : const {};
    return pack.missing(settings ?? const {}, secrets.keys).isNotEmpty;
  }
}

class _PackGenerator {
  const _PackGenerator(this.pack, this.name, this.generator);

  final Pack pack;
  final String name;
  final Generator generator;

  Source get source => pack.sources[generator.from]!;

  String get key => '${pack.id}/$name';

  String get sourceId => '${pack.id}:${generator.from}';
}

Iterable<_PackGenerator> _generatorsOf(Pack pack) => [
  for (final MapEntry(:key, :value) in pack.generators.entries)
    _PackGenerator(pack, key, value),
];

const _longestWait = Duration(seconds: 20);

Future<List<Object?>> _rows(Ref ref, SourceAt at) async {
  try {
    return await ref.watch(sourceRowsProvider(at).future).timeout(_longestWait);
  } on Object {
    return const [];
  }
}

Node _fed(Node node, String pack, Map<String, Source> sources) {
  final named = node.source;
  if (named == null || named.isAddress || named.name == null) return node;
  return switch (sources[named.name]) {
    null => node,
    final source => node.withSource(
      NodeSource(
        named.name!,
        inline: source.toJson(),
        shared: '$pack:${named.name}',
      ),
    ),
  };
}

Future<Node> _pictured(
  Node node,
  Future<String?> Function(String) picture,
) async {
  final data = node.data;
  if (!data.values.any(NodePicture.isInPack)) return node;
  return node.withVars({
    for (final MapEntry(:key, value: variable) in node.vars.entries)
      if (!NodePicture.isInPack(variable.value))
        key: variable
      else if (await picture(variable.value as String) case final found?)
        key: variable.withValue(found),
  });
}
