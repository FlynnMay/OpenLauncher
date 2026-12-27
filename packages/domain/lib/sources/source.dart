import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:openlauncher_domain/expressions/template.dart';
import 'package:openlauncher_domain/expressions/template_fill.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/json/shallow_equality.dart';
import 'package:openlauncher_domain/variables/variable.dart';

@immutable
class Source {
  const Source(
    this.address, {
    this.every,
    this.watch = false,
    this.rows = '',
    this.method = 'GET',
    this.auth,
    this.body,
    this.pack,
    this.variables = const {},
  });

  static const methods = ['GET', 'POST'];

  static const reservedVariables = {'settings', 'row', 'tables'};

  final String address;

  final int? every;

  final bool watch;

  final String rows;

  final String method;

  final String? auth;

  final Object? body;

  final String? pack;

  final Variables variables;

  bool get answeredHere =>
      address.startsWith('os://') || address.startsWith('launcher://');

  bool get isTemplate => address.contains('{{');

  String get endpoint {
    final url = Uri.parse(address);
    return '${url.scheme}://${url.host}';
  }

  Source inPack(String packId) => _copy(pack: packId);

  Source withAddress(String address) => _copy(address: address);

  Source _copy({String? address, String? pack, Object? body = _same}) => Source(
    address ?? this.address,
    every: every,
    watch: watch,
    rows: rows,
    method: method,
    auth: auth,
    body: identical(body, _same) ? this.body : body,
    pack: pack ?? this.pack,
    variables: variables,
  );

  static const Object _same = Object();

  AskedSource? askedWith(
    Map<String, Object?> given,
    Map<String, Object?> settings,
  ) {
    Object? read(String template) =>
        Template.parse(template)
            .evaluate((root) => root == 'settings' ? settings : null);
    final values = {
      for (final MapEntry(:key, :value) in variables.entries)
        key: switch (given[key]) {
          final Object? one when !_blank(one) => one,
          _ => value.result(read),
        },
    };
    final lacking = variables.entries.any(
      (variable) => variable.value.required && _blank(values[variable.key]),
    );
    return lacking ? null : (params: values, request: _filled(values));
  }

  Source _filled(Map<String, Object?> values) {
    if (variables.isEmpty) return this;
    Object? fill(Object? json) =>
        fillSlots(json, values.keys.toSet(), (root) => values[root]);
    return _copy(address: '${fill(address)}', body: fill(body));
  }

  static bool _blank(Object? value) =>
      value == null ||
      value is String && value.trim().isEmpty ||
      value is Map && value.isEmpty;

  static Source? fromJson(Object? json) {
    if (json case {'url': final String text}) {
      final address = text.trim();
      final url = Uri.tryParse(address);
      final template = address.startsWith('{{');
      if (!template &&
          (url == null ||
              !((url.isScheme('os') || url.isScheme('launcher')) &&
                      url.host.isNotEmpty ||
                  WebFetch.addressOf(text) != null))) {
        return null;
      }
      final method = '${json['method'] ?? 'GET'}'.toUpperCase();
      if (!methods.contains(method)) return null;
      return Source(
        address,
        every: switch (json['every']) {
          final num every => every.toInt().clamp(
            WebFetch.minEvery,
            WebFetch.maxEvery,
          ),
          _ => null,
        },
        watch: json['watch'] == true,
        rows: switch (json['rows']) {
          final String rows => rows.trim(),
          _ => '',
        },
        method: method,
        auth: switch (json['auth']) {
          final String auth when auth.isNotEmpty => auth,
          _ => null,
        },
        body: switch (json['body']) {
          final String body => body,
          final Map<Object?, Object?> body => jsonStringKeyed(body),
          _ => null,
        },
        variables: variablesFromJson(json['variables']),
      );
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'url': address,
    'every': ?every,
    if (watch) 'watch': true,
    if (rows.isNotEmpty) 'rows': rows,
    if (method != 'GET') 'method': method,
    'auth': ?auth,
    'body': ?body,
    if (variables.isNotEmpty)
      'variables': {
        for (final MapEntry(:key, :value) in variables.entries)
          key: value.toJson(),
      },
  };

  List<Object?> rowsOf(Object? answer) {
    final found = rows.isEmpty
        ? answer
        : Template.parse('{{answer.$rows}}').evaluate((_) => answer);
    return switch (found) {
      null => const [],
      final List<Object?> rows => rows,
      final one => [one],
    };
  }

  @override
  bool operator ==(Object other) =>
      other is Source &&
      other.address == address &&
      other.every == every &&
      other.watch == watch &&
      other.rows == rows &&
      other.method == method &&
      other.auth == auth &&
      other.pack == pack &&
      jsonEncode(other.variables.map((k, v) => MapEntry(k, v.toJson()))) ==
          jsonEncode(variables.map((k, v) => MapEntry(k, v.toJson()))) &&
      jsonEncode(other.body) == jsonEncode(body);

  @override
  int get hashCode =>
      Object.hash(address, every, watch, rows, method, auth, pack);
}

typedef AskedSource = ({Map<String, Object?> params, Source request});

typedef SourceAt = ({String id, Source source});

@immutable
class WebFetch {
  const WebFetch(
    this.id,
    this.address,
    this.every, {
    this.method = 'GET',
    this.headers = const {},
    this.body,
  });

  static const minEvery = 10, maxEvery = 24 * 60 * 60;

  final String id;
  final Uri address;

  final int every;

  final String method;

  final Map<String, String> headers;

  final String? body;

  WebFetch withHeaders(Map<String, String> headers) => WebFetch(
    id,
    address,
    every,
    method: method,
    headers: headers,
    body: body,
  );

  static Uri? addressOf(Object? url) => switch (url) {
    final String url => switch (Uri.tryParse(url.trim())) {
      final uri?
          when (uri.isScheme('http') || uri.isScheme('https')) &&
              uri.host.isNotEmpty =>
        uri,
      _ => null,
    },
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is WebFetch &&
      other.id == id &&
      other.address == address &&
      other.every == every &&
      other.method == method &&
      other.body == body &&
      mapsEqual(other.headers, headers);

  @override
  int get hashCode =>
      Object.hash(id, address, every, method, body, headers.length);
}
