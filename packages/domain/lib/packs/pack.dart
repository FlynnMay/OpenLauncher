import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/logic/variables_module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/packs/generator.dart';
import 'package:openlauncher_domain/packs/pack_auth.dart';
import 'package:openlauncher_domain/packs/pack_loader.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:openlauncher_domain/sources/source.dart';
import 'package:openlauncher_domain/tree/screen.dart';
import 'package:openlauncher_domain/tree/tree_repair.dart';
import 'package:openlauncher_domain/variables/variable.dart';

@immutable
class Pack {
  const Pack({
    required this.id,
    required this.name,
    this.version = '',
    this.author = '',
    this.licence = '',
    this.source = '',
    this.app = '',
    this.requires = const [],
    this.categories = const {},
    this.variables = const {},
    this.variableFields = const {},
    this.outdated,
    this.fields = const {},
    this.auth = const {},
    this.builtIn = false,
    this.bytes = 0,
    this.files = const [],
    this.nodes = const [],
    this.sources = const {},
    this.generators = const {},
    this.prefabs = const [],
    this.screens = const {},
    this.start,
    this.inbox,
    this.error,
  });

  static const category = 'pack';

  static bool validId(Object? id) => id is String && _id.hasMatch(id);

  static bool reads(String path) => PackLoader.reads(path);

  static Pack? fromJson(
    Object? json, {
    FieldLibrary library = const FieldLibrary(),
  }) {
    if (json is! Map || !validId(json['id'])) return null;
    final id = json['id'] as String;
    String text(String key) => switch (json[key]) {
      final String text => text,
      final num number => '$number',
      _ => '',
    };
    final variables = _variablesOf(json['variables'], id);
    return Pack(
      id: id,
      name: text('name').isEmpty ? id : text('name'),
      version: text('version'),
      author: text('author'),
      licence: text('licence'),
      source: text('source'),
      app: text('app'),
      requires: [
        if (json['requires'] case final List<Object?> packs)
          for (final pack in packs)
            if (validId(pack)) pack as String,
      ],
      categories: {
        if (json['categories'] case final Map<Object?, Object?> categories)
          for (final MapEntry(:key, :value) in categories.entries)
            if (key is String && value is String) key: value,
      },
      variables: variables,
      variableFields: json.containsKey('variableFields')
          ? _fieldsOf(json['variableFields'])
          : {
              for (final MapEntry(:key, value: variable) in variables.entries)
                key: ?variable.fieldSpec(library: library, pack: id),
            },
      outdated: json.containsKey('settings')
          ? 'pack.json has "settings", which are "variables" now: each has '
                'a "type" and may have a "value"'
          : null,
      fields: _fieldsOf(json['fields']),
      auth: PackAuthProfile.mapFromJson(json['auth']),
      builtIn: json['builtIn'] == true,
      bytes: switch (json['bytes']) {
        final num bytes => bytes.toInt(),
        _ => 0,
      },
      files: [
        if (json['files'] case final List<Object?> files)
          ...files.whereType<String>(),
      ],
    );
  }

  final String id, name, version, author, licence, source, app;
  final List<String> requires;
  final Map<String, String> categories;
  final Variables variables;
  final Map<String, FieldSpec> variableFields;
  final String? outdated;
  final Map<String, FieldSpec> fields;
  final Map<String, PackAuthProfile> auth;
  final bool builtIn;
  final int bytes;
  final List<String> files;

  final List<Node> nodes;
  final Map<String, Source> sources;
  final Map<String, Generator> generators;
  final List<Prefab> prefabs;
  final Map<String, Screen> screens;
  final String? start, inbox;
  final String? error;

  Pack read(Map<String, String> files) => PackLoader(this, files).load();

  Pack failed(String error) => copyWith(error: error);

  Node get node => Node(
    id: id,
    name: name,
    category: category,
    children: nodes,
  ).withVars(variables);

  Layout? get starting => switch (start) {
    final start? => Layout(
      screens: [...screens.values],
      inbox: inbox ?? Screen.rootId(start),
      startup: Startup(start),
    ).normalised(),
    null => null,
  };

  List<String> get iconSets => namesIn('icons');

  List<String> namesIn(String folder) => [
    for (final path in files)
      if (path.startsWith('$folder/'))
        path.substring(folder.length + 1, path.lastIndexOf('.')),
  ];

  bool supportedBy(String release) =>
      app.isEmpty || (compareVersions(release, app) ?? 0) >= 0;

  static int? compareVersions(String a, String b) {
    final left = _numbers(a), right = _numbers(b);
    if (left == null || right == null) return null;
    for (var i = 0; i < left.length || i < right.length; i++) {
      final difference =
          (i < left.length ? left[i] : 0) - (i < right.length ? right[i] : 0);
      if (difference != 0) return difference;
    }
    return 0;
  }

  Map<String, Object?> valuesWith(Map<String, Object?>? override) => {
    for (final MapEntry(:key, :value)
        in node.overridden(override).variableValues.entries)
      if (variableFields[key]?.secret != true) key: value,
  };

  bool acceptsValue(String variable, Object? value) =>
      switch (variableFields[variable]) {
        final field? => !field.secret && field.accepts(value),
        null => false,
      };

  Iterable<FieldLeaf> get leaves => variableFields.entries.expand(
    (variable) => variable.value.leaves(variable.key),
  );

  FieldLeaf? fieldAt(String? path) =>
      leaves.where((leaf) => leaf.path == path).firstOrNull;

  bool get hasSecrets => leaves.any((leaf) => leaf.secret);

  List<String> missing(
    Map<String, Object?> values,
    Iterable<String> secretsSet,
  ) => [
    for (final leaf in leaves)
      if (leaf.spec.required &&
          (leaf.secret
              ? !secretsSet.contains(leaf.path)
              : FieldSpec.isBlank(FieldSpec.valueAt(values, leaf.path))))
        leaf.spec.label.isEmpty ? leaf.path : leaf.spec.label,
  ];

  Map<String, String>? headersFor(
    String profile,
    Uri address, {
    required Map<String, Object?> values,
    required Map<String, String> secrets,
  }) => auth[profile]?.headersFor(address, settings: values, secrets: secrets);

  int usesIn(Object? saved) {
    final text = jsonEncode(saved);
    return {id, ...iconSets}.fold(
      0,
      (uses, prefix) =>
          uses +
          RegExp('(?<![\\w:-])${RegExp.escape(prefix)}:[a-z0-9_]')
              .allMatches(text)
              .length,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'version': version,
    'author': author,
    'licence': licence,
    'source': source,
    if (app.isNotEmpty) 'app': app,
    'requires': requires,
    'categories': categories,
    if (variables.isNotEmpty) ...{
      'variables': variablesToJson(variables),
      'variableFields': _fieldsJson(variableFields),
    },
    if (fields.isNotEmpty) 'fields': _fieldsJson(fields),
    if (auth.isNotEmpty)
      'auth': {
        for (final profile in auth.values) profile.name: profile.toJson(),
      },
    'builtIn': builtIn,
    'bytes': bytes,
    'files': files,
  };

  Pack copyWith({
    bool? builtIn,
    int? bytes,
    List<String>? files,
    Map<String, FieldSpec>? fields,
    List<Node>? nodes,
    Map<String, Source>? sources,
    Map<String, Generator>? generators,
    List<Prefab>? prefabs,
    Map<String, Screen>? screens,
    String? start,
    String? inbox,
    String? error,
  }) => Pack(
    id: id,
    name: name,
    version: version,
    author: author,
    licence: licence,
    source: source,
    app: app,
    requires: requires,
    categories: categories,
    variables: variables,
    variableFields: variableFields,
    outdated: outdated,
    fields: fields ?? this.fields,
    auth: auth,
    builtIn: builtIn ?? this.builtIn,
    bytes: bytes ?? this.bytes,
    files: files ?? this.files,
    nodes: nodes ?? this.nodes,
    sources: sources ?? this.sources,
    generators: generators ?? this.generators,
    prefabs: prefabs ?? this.prefabs,
    screens: screens ?? this.screens,
    start: start ?? this.start,
    inbox: inbox ?? this.inbox,
    error: error ?? this.error,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Pack &&
          other.error == error &&
          jsonEquals(other.toJson(), toJson());

  @override
  int get hashCode => Object.hash(id, name, version, builtIn, bytes);

  static final _id = RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$');
  static final _variableName = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}$');

  static List<int>? _numbers(String version) {
    final parts = version.trim().split('.').map(int.tryParse).toList();
    return parts.contains(null) || version.trim().isEmpty
        ? null
        : parts.cast<int>();
  }

  static Map<String, FieldSpec> _fieldsOf(Object? json) => {
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String) key: ?FieldSpec.fromJson(value),
  };

  static Map<String, Object?> _fieldsJson(Map<String, FieldSpec> fields) => {
    for (final MapEntry(:key, :value) in fields.entries) key: value.toJson(),
  };

  static Variables _variablesOf(Object? json, String pack) =>
      variablesFromJson({
        if (json is Map)
          for (final MapEntry(:key, :value) in json.entries)
            if (key is String && _variableName.hasMatch(key))
              key: switch (value) {
                {'type': final String type}
                    when Variable.typeOf(type).$1 == VarType.field &&
                        !type.contains(':') =>
                  {...value, 'type': '$pack:$type'},
                _ => value,
              },
      });
}
