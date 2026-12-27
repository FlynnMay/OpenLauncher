import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:openlauncher/core/packs/pack_auth.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/packs/pack_node.dart';
import 'package:openlauncher_domain/packs/variable_field.dart';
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
  });

  static final _id = RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$');
  static final _variableName = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}$');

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

  static List<int>? _numbers(String version) {
    final parts = version.trim().split('.').map(int.tryParse).toList();
    return parts.contains(null) || version.trim().isEmpty
        ? null
        : parts.cast<int>();
  }

  static bool validId(Object? id) => id is String && _id.hasMatch(id);

  final String id, name, version, author, licence;

  final String source;

  final String app;

  bool supportedBy(String release) =>
      app.isEmpty || (compareVersions(release, app) ?? 0) >= 0;

  final List<String> requires;

  final Map<String, String> categories;

  final Variables variables;

  final Map<String, FieldSpec> variableFields;

  Node nodeHolding(List<Node> nodes) =>
      packNode(id, name, nodes, variables: variables);

  Map<String, Object?> valuesWith(Map<String, Object?>? override) => {
    for (final MapEntry(:key, :value) in variableValuesOf(
      nodeHolding(const []).overridden(override),
    ).entries)
      if (variableFields[key]?.secret != true) key: value,
  };

  final String? outdated;

  final Map<String, FieldSpec> fields;

  final Map<String, PackAuthProfile> auth;

  final bool builtIn;

  final int bytes;

  final List<String> files;

  List<String> named(String folder) => [
    for (final path in files)
      if (path.startsWith('$folder/'))
        path.substring(folder.length + 1, path.lastIndexOf('.')),
  ];

  List<String> get iconSets => named('icons');

  Iterable<FieldLeaf> get leaves => variableFields.entries.expand(
    (variable) => variable.value.leaves(variable.key),
  );

  FieldLeaf? fieldAt(String path) =>
      leaves.where((leaf) => leaf.path == path).firstOrNull;

  bool get hasSecrets => leaves.any((leaf) => leaf.secret);

  List<String> missing(Map<String, Object?> values, Set<String> secretsSet) => [
    for (final leaf in leaves)
      if (leaf.spec.required &&
          (leaf.secret
              ? !secretsSet.contains(leaf.path)
              : FieldSpec.isBlank(FieldSpec.valueAt(values, leaf.path))))
        leaf.spec.label.isEmpty ? leaf.path : leaf.spec.label,
  ];

  static Pack? fromJson(
    Object? json, {
    FieldLibrary library = const FieldLibrary(),
  }) {
    if (json case {'id': final String id} when validId(id)) {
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
            : fieldsOfVariables(variables, library: library, pack: id),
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
            for (final file in files)
              if (file is String) file,
        ],
      );
    }
    return null;
  }

  static Map<String, FieldSpec> _fieldsOf(Object? json) => {
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String) key: ?FieldSpec.fromJson(value),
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
      'auth': {for (final p in auth.values) p.name: p.toJson()},
    'builtIn': builtIn,
    'bytes': bytes,
    'files': files,
  };

  static Map<String, Object?> _fieldsJson(Map<String, FieldSpec> fields) => {
    for (final MapEntry(:key, :value) in fields.entries) key: value.toJson(),
  };

  Pack copyWith({
    bool? builtIn,
    int? bytes,
    List<String>? files,
    Map<String, FieldSpec>? fields,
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
  );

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

  static Map<String, String> categoriesOf(Iterable<Pack> packs) {
    final named = <String, String>{};
    for (final MapEntry(:key, :value) in packs.expand(
      (pack) => pack.categories.entries,
    )) {
      named.putIfAbsent(key, () => value);
    }
    return named;
  }

  @override
  bool operator ==(Object other) =>
      other is Pack &&
      other.id == id &&
      other.name == name &&
      other.version == version &&
      other.author == author &&
      other.licence == licence &&
      other.source == source &&
      other.app == app &&
      listEquals(other.requires, requires) &&
      mapEquals(other.categories, categories) &&
      jsonEquals(
        variablesToJson(other.variables),
        variablesToJson(variables),
      ) &&
      mapEquals(other.variableFields, variableFields) &&
      other.outdated == outdated &&
      mapEquals(other.auth, auth) &&
      other.builtIn == builtIn &&
      other.bytes == bytes &&
      listEquals(other.files, files);

  @override
  int get hashCode => Object.hash(id, version, bytes);
}
