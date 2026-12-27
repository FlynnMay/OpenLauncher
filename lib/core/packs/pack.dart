import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:openlauncher/core/packs/pack_auth.dart';
import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/packs/pack_node.dart';
import 'package:openlauncher_domain/packs/variable_field.dart';
import 'package:openlauncher_domain/variables/variable.dart';

/// Content installed as one unit: a `.zip` holding `pack.json`, fonts in
/// `fonts/`, icon sets in `icons/`, pictures in `images/`, and a folder for
/// each feature holding its JSON, as [PackFile] describes.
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

  /// Below zero if version [a] is older than [b], zero if the same, above
  /// if newer; null if either is not dotted numbers (`1`, `0.2.1`).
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

  /// Whether [id] can name a pack or one of its icon sets.
  static bool validId(Object? id) => id is String && _id.hasMatch(id);

  final String id, name, version, author, licence;

  /// Where it is made, e.g. its repository.
  final String source;

  /// The release of the launcher it was written for, `0.1.2`; empty if it
  /// does not say. A pack outside its support is still tried, and runs until
  /// it meets an error.
  final String app;

  /// Whether the launcher at [release] is one it was written for: not older
  /// than [app].
  bool supportedBy(String release) =>
      app.isEmpty || (compareVersions(release, app) ?? 0) >= 0;

  /// The packs it names, which must be installed first.
  final List<String> requires;

  /// What its node categories are called, in the order they are listed.
  final Map<String, String> categories;

  /// The variables of its node. What the user gives them are overrides of
  /// it, and a secret's value is kept apart.
  final Variables variables;

  /// The field each variable the user can fill in is filled in by, read
  /// through to a plain one.
  final Map<String, FieldSpec> variableFields;

  /// The node the pack is, holding [nodes], the ones it defines.
  Node nodeHolding(List<Node> nodes) =>
      packNode(id, name, nodes, variables: variables);

  /// The value of each of its variables with [override] on its node. A
  /// secret's is never here.
  Map<String, Object?> valuesWith(Map<String, Object?>? override) => {
    for (final MapEntry(:key, :value) in variableValuesOf(
      nodeHolding(const []).overridden(override),
    ).entries)
      if (variableFields[key]?.secret != true) key: value,
  };

  /// What is written in a way no longer read, and how to write it now.
  final String? outdated;

  /// Its premade fields, by name, each read through to a plain field. A
  /// variable of a card may be typed as one, `<pack>:<name>`.
  final Map<String, FieldSpec> fields;

  /// How it signs requests, by profile name.
  final Map<String, PackAuthProfile> auth;

  /// Ships with the launcher, so cannot be removed: the one way it differs.
  final bool builtIn;

  /// Its size once unpacked.
  final int bytes;

  /// What it holds besides `pack.json`, by path.
  final List<String> files;

  /// The names of the files in [folder], without extensions.
  List<String> named(String folder) => [
    for (final path in files)
      if (path.startsWith('$folder/'))
        path.substring(folder.length + 1, path.lastIndexOf('.')),
  ];

  /// Ids of its icon sets: the files in `icons/`.
  List<String> get iconSets => named('icons');

  /// Every field of its variables that holds a value, by path
  /// (`address.street`).
  Iterable<FieldLeaf> get leaves => variableFields.entries.expand(
    (variable) => variable.value.leaves(variable.key),
  );

  /// The field at [path] among its variables, if there is one.
  FieldLeaf? fieldAt(String path) =>
      leaves.where((leaf) => leaf.path == path).firstOrNull;

  /// Whether any of its variables is kept secret.
  bool get hasSecrets => leaves.any((leaf) => leaf.secret);

  /// The labels of the required fields that have no value in [values] (the
  /// plain ones, nested as saved), or, for a secret, whose path is not in
  /// [secretsSet].
  List<String> missing(Map<String, Object?> values, Set<String> secretsSet) => [
    for (final leaf in leaves)
      if (leaf.spec.required &&
          (leaf.secret
              ? !secretsSet.contains(leaf.path)
              : FieldSpec.isBlank(FieldSpec.valueAt(values, leaf.path))))
        leaf.spec.label.isEmpty ? leaf.path : leaf.spec.label,
  ];

  /// From `pack.json`, or as the editor is sent it. [library] has the
  /// premade fields its variables may be typed as.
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
        // The editor is sent them read through.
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

  /// The variables in [json], each premade field a type names given in full:
  /// a bare name is one of [pack]'s own.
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

  /// How many times [saved] (a config as JSON) names something of this
  /// pack: an icon of its sets, or anything by its id.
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

  /// What [packs] call node categories, in the order they list them; the
  /// first to name one names it.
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
