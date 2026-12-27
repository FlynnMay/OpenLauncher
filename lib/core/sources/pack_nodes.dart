import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/packs/pack.dart';
import 'package:openlauncher/core/packs/pack_contents.dart';
import 'package:openlauncher/core/packs/pack_secrets.dart';
import 'package:openlauncher/core/packs/pack_store.dart';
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
    final List<PackContents> packs;
    try {
      packs = await ref.watch(packContentsProvider.future);
    } on Object {
      return const [];
    }
    if (!ref.mounted) return const [];
    final picture = ref.watch(packPictureProvider);
    final settings = ref.watch(packValuesProvider);
    final packGenerators = [
      for (final contents in packs) ..._generatorsOf(contents),
    ];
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
    for (final contents in packs) {
      final nodes = [
        ...contents.nodes,
        ...await _madeBy(contents, rows, asked, settings[contents.pack.id]),
      ];
      final own = nodes.where(
        (node) => node.id.startsWith('${contents.pack.id}:'),
      );
      for (final node in own) {
        final fed = _fed(node, contents.pack.id, contents.sources);
        made.add(await _pictured(fed, picture));
      }
    }
    return made;
  }

  Future<List<Node>> _madeBy(
    PackContents contents,
    Map<String, Future<List<Object?>>> rows,
    Map<String, AskedSource?> asked,
    Map<String, Object?>? settings,
  ) async {
    final made = <Node>[];
    for (final packGenerator in _generatorsOf(contents)) {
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
    return pack.missing(settings ?? const {}, {
      for (final MapEntry(:key, :value) in secrets.entries)
        if (value.isNotEmpty) key,
    }).isNotEmpty;
  }
}

class _PackGenerator {
  const _PackGenerator(this.contents, this.name, this.generator);

  final PackContents contents;
  final String name;
  final Generator generator;

  Pack get pack => contents.pack;
  Source get source => contents.sources[generator.from]!;

  String get key => '${pack.id}/$name';

  String get sourceId => '${pack.id}:${generator.from}';
}

Iterable<_PackGenerator> _generatorsOf(PackContents contents) => [
  for (final MapEntry(:key, :value) in contents.generators.entries)
    _PackGenerator(contents, key, value),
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
  if (!data.values.any(isPackPicture)) return node;
  return node.withVars({
    for (final MapEntry(:key, value: variable) in node.vars.entries)
      if (!isPackPicture(variable.value))
        key: variable
      else if (await picture(variable.value as String) case final found?)
        key: variable.withValue(found),
  });
}
