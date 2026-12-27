import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const packageWalls = [
  PackageWall('packages/domain', 'openlauncher_domain', flutterFree: true),
  PackageWall(
    'packages/protocol',
    'openlauncher_protocol',
    uses: {'domain'},
    flutterFree: true,
  ),
  PackageWall(
    'packages/host',
    'openlauncher_host',
    uses: {'domain', 'protocol'},
    flutterFree: true,
  ),
  PackageWall(
    'packages/capabilities',
    'openlauncher_capabilities',
    flutterFree: true,
  ),
  PackageWall(
    'packages/engine',
    'openlauncher_engine',
    uses: {'domain', 'protocol', 'capabilities'},
  ),
  PackageWall(
    'packages/links',
    'openlauncher_links',
    uses: {'domain', 'protocol', 'capabilities', 'host', 'engine'},
  ),
  PackageWall(
    'packages/adapters/android',
    'openlauncher_adapters_android',
    uses: {'capabilities'},
  ),
  PackageWall(
    'packages/adapters/fake',
    'openlauncher_adapters_fake',
    uses: {'capabilities'},
  ),
  PackageWall(
    'packages/testing',
    'openlauncher_testing',
    uses: {
      'domain',
      'protocol',
      'capabilities',
      'host',
      'engine',
      'links',
      'adapters_fake',
    },
  ),
  PackageWall(
    'apps/tv',
    'openlauncher_tv',
    uses: {
      'domain',
      'protocol',
      'capabilities',
      'host',
      'engine',
      'links',
      'adapters_android',
    },
  ),
  PackageWall(
    'apps/editor',
    'openlauncher_editor',
    uses: {'domain', 'protocol', 'capabilities', 'engine', 'links'},
  ),
  PackageWall(
    'apps/host',
    'openlauncher_host_app',
    uses: {'domain', 'protocol', 'host'},
    flutterFree: true,
  ),
];

const privatePackFiles = ['pack_loader', 'pack_file', 'pack_auth'];

class PackageWall {
  const PackageWall(
    this.path,
    this.name, {
    this.uses = const {},
    this.flutterFree = false,
  });

  final String path;
  final String name;
  final Set<String> uses;
  final bool flutterFree;

  YamlMap get pubspec => _readYaml('$path/pubspec.yaml');

  Set<String> get dependencies => {
    ...?(pubspec['dependencies'] as YamlMap?)?.keys.cast<String>(),
  };

  Set<String> get allowed => {
    name,
    for (final one in uses) 'openlauncher_$one',
  };

  Set<String> get imports =>
      _dartFilesIn('$path/lib').expand(_importsOf).toSet();
}

void main() {
  final wallPaths = {for (final wall in packageWalls) wall.path};

  test('every package has a wall', () {
    expect(_packageFolders(), wallPaths);
  });

  test('the workspace lists every package', () {
    final workspace = _readYaml('pubspec.yaml')['workspace'] as YamlList;
    expect(workspace.cast<String>().toSet(), wallPaths);
  });

  test('only the domain and the host see inside a pack', () {
    final inside = [
      for (final wall in packageWalls)
        if (!const {
          'packages/domain',
          'packages/host',
          'packages/testing',
        }.contains(wall.path))
          for (final file in _dartFilesIn('${wall.path}/lib'))
            for (final name in privatePackFiles)
              if (file.readAsStringSync().contains('/packs/$name.dart'))
                file.path,
    ];
    expect(inside, isEmpty);
  });

  test('the kernel names no area and no view', () {
    final upward = [
      for (final file in _dartFilesIn('packages/engine/lib/kernel'))
        if (_aboveTheKernel.hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(upward, isEmpty);
  });

  for (final wall in packageWalls) {
    group(wall.path, () => _checkWall(wall));
  }
}

final _aboveTheKernel = RegExp(
  r'''['"]package:openlauncher_engine/(?!kernel/)|['"](?:\.\./)+(?:areas|view)/''',
);

final _importedRoot = RegExp(
  r'''^(?:import|export) ['"](?:package:([^/'"]+)/|(dart:ui)['"])''',
  multiLine: true,
);

void _checkWall(PackageWall wall) {
  test('is named ${wall.name}', () {
    expect(wall.pubspec['name'], wall.name);
  });

  test('depends only on the packages below it', () {
    expect(_ours(wall.dependencies).difference(wall.allowed), isEmpty);
  });

  test('imports only itself and the packages below it', () {
    expect(_ours(wall.imports).difference(wall.allowed), isEmpty);
  });

  if (!wall.flutterFree) return;
  test('never uses Flutter', () {
    expect(wall.dependencies.where(_isFlutter), isEmpty);
    expect(wall.imports.where(_isFlutter), isEmpty);
  });
}

YamlMap _readYaml(String path) =>
    loadYaml(File(path).readAsStringSync()) as YamlMap;

Set<String> _packageFolders() => {
  for (final root in ['packages', 'apps'])
    for (final entry in Directory(root).listSync(recursive: true))
      if (_isPubspec(entry)) entry.parent.path,
};

bool _isPubspec(FileSystemEntity entry) =>
    entry is File &&
    entry.path.endsWith('/pubspec.yaml') &&
    !entry.path.contains('/.');

List<File> _dartFilesIn(String path) {
  final folder = Directory(path);
  if (!folder.existsSync()) return const [];
  return [
    for (final entry in folder.listSync(recursive: true))
      if (entry is File && entry.path.endsWith('.dart')) entry,
  ];
}

Iterable<String> _importsOf(File file) => _importedRoot
    .allMatches(file.readAsStringSync())
    .map((match) => match.group(1) ?? match.group(2)!);

Set<String> _ours(Set<String> packages) =>
    packages.where((name) => name.startsWith('openlauncher')).toSet();

bool _isFlutter(String name) =>
    name == 'flutter' || name.startsWith('flutter_') || name == 'dart:ui';
