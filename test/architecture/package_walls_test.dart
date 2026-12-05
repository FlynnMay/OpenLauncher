import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// Every package of the sweep (#48) and the packages below it that it may use.
const packageWalls = [
  PackageWall(
    'packages/openlauncher_domain',
    'openlauncher_domain',
    uses: {},
    flutterFree: true,
  ),
  PackageWall(
    'packages/protocol',
    'openlauncher_protocol',
    uses: {'openlauncher_domain'},
    flutterFree: true,
  ),
  PackageWall(
    'packages/host',
    'openlauncher_host',
    uses: {'openlauncher_domain', 'openlauncher_protocol'},
    flutterFree: true,
  ),
  PackageWall(
    'packages/capabilities',
    'openlauncher_capabilities',
    uses: {'openlauncher_domain'},
  ),
  PackageWall(
    'packages/engine',
    'openlauncher_engine',
    uses: {
      'openlauncher_domain',
      'openlauncher_protocol',
      'openlauncher_capabilities',
    },
  ),
  PackageWall(
    'packages/links',
    'openlauncher_links',
    uses: {
      'openlauncher_domain',
      'openlauncher_protocol',
      'openlauncher_host',
      'openlauncher_engine',
    },
  ),
  PackageWall(
    'packages/adapters/android',
    'openlauncher_adapters_android',
    uses: {'openlauncher_domain', 'openlauncher_capabilities'},
  ),
  PackageWall(
    'packages/adapters/fake',
    'openlauncher_adapters_fake',
    uses: {'openlauncher_domain', 'openlauncher_capabilities'},
  ),
];

class PackageWall {
  const PackageWall(
    this.path,
    this.name, {
    required this.uses,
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

  for (final wall in packageWalls) {
    group(wall.path, () => _checkWall(wall));
  }
}

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

final _importedRoot = RegExp(
  r'''^(?:import|export) ['"](?:package:([^/'"]+)/|(dart:ui)['"])''',
  multiLine: true,
);

void _checkWall(PackageWall wall) {
  test('is named ${wall.name}', () {
    expect(wall.pubspec['name'], wall.name);
  });

  test('depends only on the packages below it', () {
    expect(_ours(wall.dependencies).difference(wall.uses), isEmpty);
  });

  test('imports only itself and the packages below it', () {
    final allowed = {...wall.uses, wall.name};
    expect(_ours(wall.imports).difference(allowed), isEmpty);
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
  for (final entry in Directory('packages').listSync(recursive: true))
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
