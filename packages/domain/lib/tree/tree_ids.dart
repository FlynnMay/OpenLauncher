import 'package:openlauncher_domain/save/screens.dart';

String slugOf(String name, [String fallback = 'item']) {
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? fallback : slug;
}

const _registries = {
  'com',
  'org',
  'net',
  'io',
  'co',
  'app',
  'dev',
  'me',
  'tv',
  'edu',
  'gov',
  'info',
  'xyz',
};

const _hosts = {'gh', 'github', 'gitlab', 'codeberg'};

String packageSlug(String package) {
  var parts = package.split('.').where((part) => part.isNotEmpty).toList();
  bool registry(String part) =>
      !_hosts.contains(part) &&
      (_registries.contains(part) || part.length == 2);
  while (parts.length > 1 && registry(parts.first.toLowerCase())) {
    parts = parts.sublist(1);
  }
  if (parts.length > 2 && _hosts.contains(parts.first.toLowerCase())) {
    parts = parts.sublist(2);
  }
  return slugOf(parts.join('-'), 'app');
}

String freeId(String wanted, Set<String> used) {
  var id = wanted;
  for (var n = 2; used.contains(id); n++) {
    id = '$wanted-$n';
  }
  return id;
}

extension LayoutIds on Layout {
  Set<String> get itemIds => {
    for (final screen in screens) screen.id,
    for (final component in all) component.id,
  };

  String itemIdFor(String name) => freeId(slugOf(name), itemIds);

  String containerIdFor([String title = '', String fallback = 'layout']) =>
      freeId(slugOf(title, fallback), itemIds);
}
