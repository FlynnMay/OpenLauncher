import 'dart:convert';

import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/address.dart';
import 'package:openlauncher_domain/save/app_version.dart';
import 'package:openlauncher_domain/save/legacy/v1_to_v2.dart';
import 'package:openlauncher_domain/save/legacy/v2_to_v3.dart';
import 'package:openlauncher_domain/save/legacy/v2_to_v3_overlays.dart';
import 'package:openlauncher_domain/save/legacy/v2_to_v3_panes.dart';
import 'package:openlauncher_domain/save/legacy/v2_to_v3_slots.dart';
import 'package:openlauncher_domain/save/legacy/v2_to_v3_visibility.dart';
import 'package:openlauncher_domain/save/save_json.dart';

export 'package:openlauncher_domain/save/save_json.dart' show Json;

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// Counts format changes; a shipped [Migration] never changes.
const saveVersion = 4;

/// One change to a save's JSON, named so it can be run on its own. Run on a
/// save without what it changes, it changes nothing; run twice, it changes
/// nothing more.
class Rule {
  const Rule(this.name, this.what, this.apply);

  final String name;
  final String what;
  final void Function(Json save) apply;
}

class Migration {
  const Migration({
    required this.from,
    required this.to,
    required this.since,
    required this.rules,
  });

  final int from;
  final int to;

  /// The release that brought it.
  final String since;

  final List<Rule> rules;

  void apply(Json save) {
    for (final rule in rules) {
      rule.apply(save);
    }
  }
}

/// One step per release. Those from 0.1.0 and 0.1.1 are frozen in `legacy/`.
const migrations = <Migration>[
  Migration(
    from: 1,
    to: 2,
    since: '0.2.0',
    rules: [
      Rule(
        'withoutAdbActions',
        'Force stop and automatic setup are removed',
        withoutAdbActions,
      ),
    ],
  ),
  Migration(
    from: 2,
    to: 3,
    since: '0.2.0',
    rules: [
      Rule(
        'operationsByAddress',
        'Operations and machinery are named by address',
        operationsByAddress,
      ),
      Rule('feedsAsSources', 'Feeds are sources', feedsAsSources),
      Rule('packIds', 'What the launcher ships is named by its pack', packIds),
      Rule(
        'quickActionsAsPrefab',
        'The quick actions are a prefab',
        quickActionsAsPrefab,
      ),
      Rule(
        'templatesRecorded',
        'Folders and sidebars record their template',
        templatesRecorded,
      ),
      Rule(
        'closeOnPressRecorded',
        'A docked pane says whether a press closes it',
        closeOnPressRecorded,
      ),
      Rule('nodesAndModules', 'Panes are nodes with modules', nodesAndModules),
      Rule(
        'templatesLinked',
        'Folders and sidebars are instances holding what is in them',
        templatesLinked,
      ),
      Rule('inlineDocksCentred', 'Nothing docks inline', inlineDocksCentred),
      Rule(
        'panelsWrittenOut',
        'A pane writes out its box; one with a heading is a Section',
        panelsWrittenOut,
      ),
      Rule(
        'overlaysForLayers',
        'Layers are screens, and what made them makes Overlays',
        overlaysForLayers,
      ),
      Rule(
        'visibilityAsModule',
        'Visibility is a module every node has',
        visibilityAsModule,
      ),
    ],
  ),
  Migration(
    from: 3,
    to: 4,
    since: '0.3.0',
    rules: [
      Rule(
        'popupCloseAsOverlayClose',
        'Closing a popup is closing an overlay',
        _popupCloseAsOverlayClose,
      ),
      Rule('stepsInOneShape', 'A step is {do, node, with}', _stepsInOneShape),
      Rule('feedsAreSources', 'A feed is a source module', _feedsAreSources),
      Rule('docksAreOverlays', 'A dock is an overlay', _docksAreOverlays),
      Rule(
        'weatherAsPackData',
        'The weather place is the System pack\'s; the old weather prefab goes',
        _weatherAsPackData,
      ),
      Rule(
        'oneLibraryAndClients',
        'Nodes and prefabs are the library; the screens are the TV client\'s',
        _oneLibraryAndClients,
      ),
      Rule(
        'overridesInTheLibrary',
        'Names and pictures: overrides on pack nodes, set on your own nodes',
        _overridesInTheLibrary,
      ),
      Rule(
        'packSettingsAreVariables',
        'What you gave a pack is an override of its variables',
        _packSettingsAreVariables,
      ),
    ],
  ),
];

/// A save with no version is current.
int versionOf(Map<Object?, Object?> save) => switch (save) {
  {'v': final num version} => version.toInt(),
  {'layout': {'v': final num version}} => version.toInt(),
  _ => saveVersion,
};

bool isNewer(Map<Object?, Object?> save) => versionOf(save) > saveVersion;

Iterable<Migration> pending(
  Map<Object?, Object?> save, {
  List<Migration> steps = migrations,
}) {
  final version = versionOf(save);
  return steps.where((step) => step.from >= version);
}

/// Throws [FormatException] if a rule fails or the save [isNewer].
Json migrate(Map<Object?, Object?> save, {List<Migration> steps = migrations}) {
  if (isNewer(save)) {
    throw FormatException(switch (save['app']) {
      final String app =>
        'Saved by OpenLauncher $app, newer than this one ($appVersion). '
            'Update to read it.',
      _ => 'Saved by a newer OpenLauncher. Update to read it.',
    });
  }
  final needed = pending(save, steps: steps).toList();
  if (needed.isEmpty) return jsonObject(save);
  final next = _deepCopy(save);
  for (final step in needed) {
    step.apply(next);
  }
  final version = needed.last.to;
  next['v'] = version;
  if (next['layout'] case final Json layout) layout['v'] = version;
  return next;
}

/// The rule called [name], in any step.
Rule? ruleNamed(String name) =>
    [for (final step in migrations) ...step.rules]
        .where((rule) => rule.name == name)
        .firstOrNull;

/// [save] with [rule] alone run on a copy; its version is left as it was.
Json applyRule(Map<Object?, Object?> save, Rule rule) {
  final next = _deepCopy(save);
  rule.apply(next);
  return next;
}

Json migrateLayout(Map<Object?, Object?> layout) {
  final version = switch (layout['v']) {
    final num version => version.toInt(),
    _ => saveVersion,
  };
  if (version == saveVersion) return jsonObject(layout);
  final next = migrate({'v': version, 'layout': layout});
  final screens = jsonObject(jsonObject(next['clients'])[_tvClient]);
  return {
    'v': saveVersion,
    ...without(screens, {'name'}),
  };
}

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

Json _deepCopy(Map<Object?, Object?> json) =>
    jsonObject(jsonDecode(jsonEncode(json)));

const _popupClose = 'launcher://popups/close';
const _overlayClose = 'launcher://overlay/close';

/// Closing a popup is closing the overlay the step fired in.
void _popupCloseAsOverlayClose(Json save) => _closesRewritten(save);

void _closesRewritten(Object? json) {
  switch (json) {
    case final Json map:
      if (map['run'] == _popupClose) map['run'] = _overlayClose;
      map.values.forEach(_closesRewritten);
    case final List<Object?> list:
      list.forEach(_closesRewritten);
  }
}

/// A step is `{do, node, with}`: `run` held the address, `entity` the node.
void _stepsInOneShape(Json save) => _reshaped(save);

const _triggers = {'press', 'hold', 'focus', 'blur', 'reveal', 'hide'};
const _oldNodeKey = 'entity';

void _reshaped(Object? json) {
  switch (json) {
    case final Json map:
      _reshapeHeld(map);
      map.values.forEach(_reshaped);
    case final List<Object?> list:
      list.forEach(_reshaped);
  }
}

/// The steps a trigger lists and the actions a node offers, wherever kept.
void _reshapeHeld(Json map) {
  for (final key in map.keys.toList()) {
    switch (map[key]) {
      case final List<Object?> steps when _triggers.contains(key):
        map[key] = [for (final step in steps) _stepOf(step)];
      case final Json actions when key == 'actions':
        map[key] = actions.map((name, one) => MapEntry(name, _actionOf(one)));
    }
  }
}

Object? _stepOf(Object? old) => switch (old) {
  {'run': final String address} => _addressStep(address, old as Json),
  {'do': final String name}
      when !old.containsKey('with') && !old.containsKey('node') =>
    _actionStep(name, old as Json),
  _ => old,
};

Json _addressStep(String address, Json old) {
  final args = {...jsonObject(old['with'])};
  final node = args.remove(_oldNodeKey);
  return {'do': address, 'node': ?node, if (args.isNotEmpty) 'with': args};
}

Json _actionStep(String name, Json old) {
  final args = without(old, {'do', _oldNodeKey});
  return {
    'do': name,
    'node': ?old[_oldNodeKey],
    if (args.isNotEmpty) 'with': args,
  };
}

Object? _actionOf(Object? old) {
  if (old is! Json || old['run'] is! String) return old;
  final then = switch (old['then']) {
    final List<Object?> several => several,
    null => const <Object?>[],
    final one => [one],
  };
  return {
    'do': old['run'],
    ...without(old, {'run', 'then'}),
    if (then.isNotEmpty) 'then': [for (final step in then) _thenStep(step)],
  };
}

/// What followed an action is a step: its address and what it gave.
Object? _thenStep(Object? old) => switch (old) {
  {'run': final String address} => {
    'do': address,
    if (old['with'] case final Json args when args.isNotEmpty) 'with': args,
  },
  _ => old,
};

/// A feed is a source; the module names it `from`.
void _feedsAreSources(Json save) {
  for (final node in objectsIn(save, 'entities')) {
    if (node.remove('feed') case final Object source) node['source'] = source;
  }
  _modulesRenamed(save);
}

void _modulesRenamed(Object? json) {
  switch (json) {
    case final Json map:
      if (map['modules'] case final Json modules) _feedModuleRenamed(modules);
      map.values.forEach(_modulesRenamed);
    case final List<Object?> list:
      list.forEach(_modulesRenamed);
  }
}

void _feedModuleRenamed(Json modules) {
  final feed = modules.remove('feed');
  if (feed is! Json) return;
  modules['source'] = {
    for (final MapEntry(:key, :value) in feed.entries)
      key == 'source' ? 'from' : key: value,
  };
}

/// A dock is an overlay: `position` is its `dock`, `center` is `middle`.
void _docksAreOverlays(Json save) => _docksJoined(save, false);

/// [partial]: under an instance or overrides, which add to a docked prefab.
void _docksJoined(Object? json, bool partial) {
  switch (json) {
    case final Json map:
      final inPrefab = partial || map.containsKey('prefab');
      if (map['modules'] case final Json modules) {
        _dockJoined(modules, inPrefab);
      }
      for (final MapEntry(:key, :value) in map.entries) {
        _docksJoined(value, inPrefab || key == 'overrides');
      }
    case final List<Object?> list:
      for (final item in list) {
        _docksJoined(item, partial);
      }
  }
}

void _dockJoined(Json modules, bool partial) {
  final dock = modules.remove('dock');
  if (dock is! Json || _off(dock)) return;
  final at = switch (dock['position']) {
    'center' => 'middle',
    final String at => at,
    _ => null,
  };
  if (at == null && !partial) return;
  final values = {
    ...without(dock, {'position'}),
    'dock': ?at,
  };
  modules['overlay'] = switch (modules['overlay']) {
    final Json overlay when !_off(overlay) => {...values, ...overlay},
    _ => values,
  };
}

bool _off(Json module) => module[enabledKey] == false;

const _systemPack = 'system';
const _oldWeatherPrefab = 'system:weather';

/// The weather place is the System pack's location; old prefab copies go.
void _weatherAsPackData(Json save) {
  _placeAsLocationSetting(save);
  _oldWeatherCopyDropped(save);
}

void _placeAsLocationSetting(Json save) {
  final place = save.remove('place');
  if (place is! Json) return;
  final settings = jsonObject(save['packSettings'] ?? <String, Object?>{});
  final system = jsonObject(settings[_systemPack] ?? <String, Object?>{});
  system.putIfAbsent('location', () => place);
  settings[_systemPack] = system;
  save['packSettings'] = settings;
}

void _oldWeatherCopyDropped(Json save) {
  if (save['prefabs'] case final List<Object?> prefabs) {
    prefabs.removeWhere(_readsOldWeatherEntity);
  }
}

bool _readsOldWeatherEntity(Object? prefab) {
  if (prefab is! Json || prefab['id'] != _oldWeatherPrefab) return false;
  final variables = jsonObject(
    jsonObject(jsonObject(prefab['root'])['modules'])['variables'],
  );
  return jsonObject(variables['source'])['value'] == _oldWeatherPrefab;
}

/// The client a 0.2.0 save's screens become.
const _tvClient = 'tv';

const _userCategory = 'value';

/// Nodes and prefabs are the library, as node JSON; the screens and where new
/// apps go are the TV client's.
void _oneLibraryAndClients(Json save) {
  final library = jsonObject(save['library']);
  if (library.containsKey('nodes') || save.containsKey('clients')) return;
  final layout = save.remove('layout');
  final entities = save.remove('entities');
  final prefabs = save.remove('prefabs');
  save['library'] = {
    ...library,
    'nodes': [
      if (entities is List<Object?>)
        for (final entity in entities)
          if (entity case {'id': final String id} when id.isNotEmpty)
            _nodeOfEntity(entity as Json),
    ],
    'prefabs': ?prefabs,
  };
  save['clients'] = {
    _tvClient: {
      'name': 'TV',
      if (layout is Json) ...without(layout, {'v'}),
    },
  };
}

/// Entity JSON as node JSON: its data are public variables.
Json _nodeOfEntity(Json entity) {
  final name = switch (entity['label']) {
    final String label when label.isNotEmpty => label,
    _ => entity['id'],
  };
  final variables = {
    if (entity['name'] case final String device when device.isNotEmpty)
      'name': _public(device),
    if (entity['data'] case final Json data)
      for (final MapEntry(:key, :value) in data.entries) key: _public(value),
  };
  final modules = {
    if (variables.isNotEmpty) 'variables': variables,
    'source': ?switch (entity['source']) {
      final String from when from.trim().isNotEmpty => {'from': from.trim()},
      final Json inline => {'inline': inline},
      _ => null,
    },
    if (entity['actions'] case final Json actions when actions.isNotEmpty)
      'actions': actions,
  };
  return {
    'id': entity['id'],
    'name': name,
    'category': switch (entity['category']) {
      final String category when category.isNotEmpty => category,
      _ => _userCategory,
    },
    if (entity['placed'] == true) 'inbox': true,
    if (modules.isNotEmpty) 'modules': modules,
  };
}

Json _public(Object? value) => {'value': value, 'access': 'public'};

/// What an uploaded file is saved as: `host://files/<id>`.
const _uploadedFile = 'host://files/';

/// The key a picture of a node on a screen had.
const _screenNodePicture = 'node:';

/// Names and pictures given to nodes: an override for a pack's node, set on
/// the node itself for the user's own and for one on a screen. A borrowed
/// picture reads the other node's.
void _overridesInTheLibrary(Json save) {
  final names = jsonStringKeyed(save.remove('names'));
  final pictures = jsonStringKeyed(save.remove('iconOverrides'));
  final borrowed = jsonStringKeyed(save.remove('iconSources'));
  if (names.isEmpty && pictures.isEmpty && borrowed.isEmpty) return;
  final library = jsonStringKeyed(save['library']);
  final overrides = jsonStringKeyed(library['overrides']);
  void give(String id, {String? name, Json variables = const {}}) {
    if (!_givenToOwnNode(save, id, name, variables)) {
      overrides[id] = _overrideWith(jsonObject(overrides[id]), name, variables);
    }
  }

  for (final MapEntry(key: id, value: name) in names.entries) {
    if (name is String && name.trim().isNotEmpty) give(id, name: name);
  }
  for (final MapEntry(:key, value: path) in pictures.entries) {
    if (path is! String) continue;
    final file = '$_uploadedFile${path.split('/').last}';
    if (key.startsWith(_screenNodePicture)) {
      _pictureOnScreenNode(
        save,
        key.substring(_screenNodePicture.length),
        file,
      );
    } else {
      give(key, variables: {'icon': file, 'shape': 'banner'});
    }
  }
  for (final MapEntry(key: id, value: from) in borrowed.entries) {
    final address = from is String ? addressForId(from) : null;
    if (address == null) continue;
    give(
      id,
      variables: {
        for (final key in const ['icon', 'shape']) key: '{{$address.$key}}',
      },
    );
  }
  save['library'] = {
    ...library,
    if (overrides.isNotEmpty) 'overrides': overrides,
  };
}

Json _overrideWith(Json was, String? name, Json variables) {
  if (variables.isEmpty) return {...was, 'name': ?name};
  final modules = jsonObject(was['modules']);
  return {
    ...was,
    'name': ?name,
    'modules': {
      ...modules,
      'variables': {
        ...jsonObject(modules['variables']),
        for (final MapEntry(:key, :value) in variables.entries)
          key: {'value': value},
      },
    },
  };
}

/// What the user gave a pack's settings: an override of the variables of the
/// pack's node. One already there stays.
void _packSettingsAreVariables(Json save) {
  final settings = jsonStringKeyed(save.remove('packSettings'));
  if (settings.isEmpty) return;
  final library = jsonStringKeyed(save['library']);
  final overrides = jsonStringKeyed(library['overrides']);
  for (final MapEntry(key: pack, value: values) in settings.entries) {
    final was = jsonObject(overrides[pack]);
    final given = jsonObject(jsonObject(was['modules'])['variables']);
    final variables = {
      for (final MapEntry(:key, :value) in jsonStringKeyed(values).entries)
        if (value != null && !given.containsKey(key)) key: value,
    };
    if (variables.isNotEmpty) {
      overrides[pack] = _overrideWith(was, null, variables);
    }
  }
  save['library'] = {
    ...library,
    if (overrides.isNotEmpty) 'overrides': overrides,
  };
}

/// Whether [id] is one of the user's nodes, now given [name] and
/// [variables]: node JSON in the library, or entity JSON before it.
bool _givenToOwnNode(Json save, String id, String? name, Json variables) {
  for (final node in objectsIn(jsonObject(save['library']), 'nodes')) {
    if (node['id'] != id) continue;
    if (name != null) node['name'] = name;
    if (variables.isNotEmpty) {
      _setVariables(node, {
        for (final MapEntry(:key, :value) in variables.entries)
          key: _public(value),
      });
    }
    return true;
  }
  for (final entity in objectsIn(save, 'entities')) {
    if (entity['id'] != id) continue;
    if (name != null) entity['label'] = name;
    entity['data'] = {...jsonObject(entity['data']), ...variables};
    return true;
  }
  return false;
}

/// Gives node [id] on a screen picture [file]; a node no longer there
/// drops it.
void _pictureOnScreenNode(Json save, String id, String file) {
  final screens = [
    ...objectsIn(jsonObject(jsonObject(save['clients'])[_tvClient]), 'screens'),
    ...objectsIn(jsonObject(save['layout']), 'screens'),
  ];
  for (final screen in screens) {
    if (_nodeIn(screen['root'], id) case final node?) {
      _setVariables(node, {
        'icon': {'value': file},
      });
      return;
    }
  }
}

Json? _nodeIn(Object? node, String id) {
  if (node is! Json) return null;
  if (node['id'] == id) return node;
  for (final child in objectsIn(node, 'children')) {
    if (_nodeIn(child, id) case final found?) return found;
  }
  return null;
}

void _setVariables(Json node, Json variables) {
  final modules = {...jsonObject(node['modules'])};
  modules['variables'] = {...jsonObject(modules['variables']), ...variables};
  node['modules'] = modules;
}
