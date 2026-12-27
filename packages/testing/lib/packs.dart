import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/actions/trigger.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/packs/icon_set.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/packs/pack_file.dart';
import 'package:openlauncher_domain/packs/packs.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/style/style.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_engine/areas/screens/last_screen_store.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/view/widgets/pack_icon.dart';
import 'package:openlauncher_testing/host.dart';

final materialSet = IconSet.fromJson(
  'material',
  jsonDecode(File('packs/material/icons/material.json').readAsStringSync()),
)!;

const materialPack = Pack(
  id: 'material',
  name: 'Material Symbols',
  version: '1',
  author: 'Google',
  licence: 'Apache-2.0',
  builtIn: true,
  bytes: 2 << 20,
  files: ['fonts/material-symbols-outlined.ttf', 'icons/material.json'],
);

final systemPack =
    Pack.fromJson(
      jsonDecode(File('packs/system/pack.json').readAsStringSync()),
      library: FieldLibrary({
        for (final file in Directory('packs/system').listSync(recursive: true))
          if (file is File)
            if (PackFile.of(file.path.substring('packs/system/'.length))
                case final PackFile found when found.type == PackType.field)
              for (final item in found.items(
                file.path,
                jsonDecode(file.readAsStringSync()),
              ))
                'system:${item.name}': item.json,
      }),
    )!.copyWith(
      builtIn: true,
      files: [
        for (final file in Directory('packs/system').listSync(recursive: true))
          if (file is File && !file.path.endsWith('pack.json'))
            file.path.substring('packs/system/'.length),
      ]..sort(),
    );

List<Prefab> get systemPrefabs => _systemContents.prefabs;

final _systemContents = systemPack.read({
  for (final path in systemPack.files.where(Pack.reads))
    path: File('packs/system/$path').readAsStringSync(),
});

Layout homeLayout([List<String> order = const []]) {
  final home = _systemContents.starting!;
  return home.rebuild(
    (container, items) => container.id != home.inbox
        ? items
        : [...items, for (final id in order) cardOf(id, id: Node.autoId(id))],
  );
}

const cardPrefabId = 'system:app-card';
const folderPrefabId = 'system:folder-card';
const folderId = 'system:folder';
const sidebarId = 'system:sidebar';
const sectionId = 'system:section';
const appCategory = 'app';
const inputCategory = 'input';
const launcherCategory = 'launcher';
const sourceNode = '{{source.id}}';
String appId(String package) => 'system:app/$package';
String inputId(String input) => 'system:input/$input';

Prefab systemPrefab(String id) =>
    systemPrefabs.firstWhere((prefab) => prefab.id == id);

Map<String, Prefab> get systemPrefabMap => {
  for (final prefab in systemPrefabs) prefab.id: prefab,
};

Node cardOf(
  String nodeId, {
  required String id,
  String prefab = cardPrefabId,
  double w = 1,
  double h = 1,
  double? x,
  double? y,
  String? variant,
  Overrides overrides = const Overrides(),
  Style style = const {},
  Triggers on = const {},
}) => Node.of(
  nodeId,
  id: id,
  prefab: prefab,
  variable: 'source',
  w: w,
  h: h,
  x: x,
  y: y,
  variant: variant,
  overrides: overrides,
  style: style,
  on: on,
);

Node drawn(
  String id,
  String visual, {
  Map<String, Object?> values = const {},
  double w = 1,
  double h = 1,
  double? x,
  double? y,
  Style style = const {},
  Triggers on = const {},
  Variables vars = const {},
}) => Node(
  id: id,
  modules: {
    visual: values,
    if (style.isNotEmpty) styleModule.name: style,
    if (vars.isNotEmpty) variablesModule.name: variablesToJson(vars),
    if (on.isNotEmpty) triggersModule.name: triggersToJson(on),
    if (on.containsKey(Trigger.press) || on.containsKey(Trigger.hold))
      focusModule.name: const {},
  },
).sized(w, h, x: x, y: y);

Node? placedCard(String nodeId, String id) => cardOf(nodeId, id: id);

Node holding(Node instance, List<Node> nodes, {String slot = 'content'}) =>
    instance.copyWith(
      children: [
        for (final holder in instance.children)
          holder.slotVariable == slot
              ? holder.copyWith(children: nodes)
              : holder,
      ],
    );

Node folderOf(String id, {String title = '', List<Node> children = const []}) =>
    holding(
      dockedInstance(systemPrefab(folderId), id),
      children,
    ).copyWith(name: title);

Node section(
  String id,
  String name, {
  Map<String, Object?> layout = const {},
  List<Node> children = const [],
}) => holding(systemPrefab(sectionId).blank(id), children).copyWith(
  name: name,
  overrides: Overrides({
    if (layout.isNotEmpty)
      'content': {
        'modules': {'layout': layout},
      },
  }),
);

Node sidebarOf(String id, String edge, {List<Node> children = const []}) =>
    holding(dockedInstance(systemPrefab(sidebarId), id, dock: edge), children);

Node drawnInstance(Node instance) => resolved(instance, systemPrefabMap);

Triggers barTriggers() => systemPrefab(sidebarId).root.on;

Triggers folderTriggers() => systemPrefab(folderId).root.on;

LauncherConfig get startingConfig =>
    LauncherConfig(layout: homeLayout(), ownLayout: false);

final systemContents = packsProvider.overrideWith(
  (ref) async => Packs([_systemContents]),
);

final List<Override> launcherOverrides = launcherOverridesKeeping(
  MemoryLastScreenStore(),
);

List<Override> launcherOverridesKeeping(LastScreenStore lastScreen) =>
    launcherOverridesWith(lastScreen: lastScreen);

List<Override> launcherOverridesWith({
  LastScreenStore? lastScreen,
  HistoryStore? history,
  SecretStore? secrets,
  List<Area>? areas,
}) => [
  lastScreenStoreProvider.overrideWithValue(
    lastScreen ?? MemoryLastScreenStore(),
  ),
  ...localHost(
    packs: SourcePacks([materialPack, systemPack]),
    history: history,
    secrets: secrets,
    areas: areas,
  ),
  iconSetProvider.overrideWith(
    (ref, id) async => id == 'material' ? materialSet : null,
  ),
];

Finder packIcon(String name) => find.byWidgetPredicate(
  (widget) => widget is PackIcon && widget.name == name,
);

final fontBytes = Uint8List.fromList([0, 1, 0, 0, 0, 0, 0, 0]);

Uint8List zipOf(Map<String, Object> files) {
  final archive = Archive();
  for (final MapEntry(key: path, value: content) in files.entries) {
    archive.add(
      ArchiveFile.bytes(
        path,
        content is String ? utf8.encode(content) : content as List<int>,
      ),
    );
  }
  return ZipEncoder().encodeBytes(archive);
}

Uint8List packZip(
  String id, {
  String version = '1',
  Map<String, int> icons = const {'lamp': 0xe001},
}) => zipOf({
  'pack.json': jsonEncode({'id': id, 'name': 'Pack $id', 'version': version}),
  'fonts/$id.ttf': fontBytes,
  'icons/$id.json': jsonEncode({
    'name': 'Icons $id',
    'font': '$id.ttf',
    'categories': ['Things'],
    'icons': {
      for (final MapEntry(key: name, value: code) in icons.entries)
        name: [code, 0, 'light bulb'],
    },
  }),
});

Uint8List folderZip(String id) => zipOf({
  for (final file in Directory('packs/$id').listSync(recursive: true))
    if (file is File)
      file.path.substring('packs/$id/'.length): file.readAsBytesSync(),
});

Future<void> closePacks(ProviderContainer container) async {
  try {
    await container.host.packs.all();
  } finally {
    container.dispose();
  }
}

class BundledPacks extends CachingAssetBundle {
  BundledPacks([this.zips = const {}]);

  final Map<String, Uint8List> zips;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'assets/packs/index.json') {
      return ByteData.sublistView(
        utf8.encode(
          jsonEncode({
            for (final MapEntry(key: id, value: zip) in zips.entries)
              id: '${getCrc32(zip)}',
          }),
        ),
      );
    }
    final id = key.split('/').last.replaceAll('.zip', '');
    if (zips[id] case final zip?) return ByteData.sublistView(zip);
    throw FlutterError('No asset $key');
  }
}

extension Holds on Node {
  Node holds({required List<Node> children}) => holding(this, children);
}
