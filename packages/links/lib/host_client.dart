import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:openlauncher_capabilities/capabilities.dart';
import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/json/json_decode.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_links/session_client.dart';
import 'package:openlauncher_protocol/protocol.dart';

typedef VisualOffer = ({
  String module,
  String label,
  double w,
  double h,
  Map<String, Object?> values,
});

typedef Reply = ({int status, String body});

typedef SendFile = Future<Reply> Function(
  String method,
  Uri uri, {
  Map<String, String> headers,
});

typedef AskedStep = ({int id, Step step});

typedef MediaFile = ({String id, String url, int bytes, bool used});

class HostPage {
  const HostPage({
    required this.nodes,
    required this.config,
    required this.visuals,
    this.packs = const [],
    this.secrets = const {},
    this.secretsVersion = 0,
    this.widgetProviders = const {},
    this.access = const {},
    this.nowPlaying,
    this.update = const UpdateState(),
  });

  final List<Node> nodes;

  final LauncherConfig config;
  final List<VisualOffer> visuals;

  final List<Pack> packs;

  final Map<String, Set<String>> secrets;

  final int secretsVersion;

  HostState get host => HostState(
    config: config,
    packs: packs,
    secrets: secrets,
    secretsVersion: secretsVersion,
  );

  DeviceReport get report => DeviceReport(
    nodes: nodes,
    update: update.toJson(),
    access: {
      for (final MapEntry(:key, :value) in access.entries) key.name: value,
    },
    nowPlaying: switch (nowPlaying) {
      final playing? => {
        'package': playing.packageName,
        'app': playing.appLabel,
        'title': playing.title,
        'artist': playing.artist,
        'playing': playing.playing,
        'art': playing.artPath,
      },
      null => null,
    },
  );

  final Map<String, String> widgetProviders;

  final Map<Access, bool> access;

  final NowPlaying? nowPlaying;

  final UpdateState update;
}

class HostRefused implements Exception {
  const HostRefused(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => 'Exception: $message';
}

class HostClient {
  HostClient({
    http.Client? client,
    void Function()? onRefused,
    Uri? base,
    this._fileAt,
  }) : _base = base ?? Uri.base,
       _client = client is SessionClient
           ? client
           : SessionClient(client ?? http.Client(), onRefused: onRefused);

  final SessionClient _client;

  final Uri _base;
  final String Function(String path)? _fileAt;
  final _steps = StreamController<AskedStep>.broadcast();
  void Function()? connected;
  String? _hostText;
  HostState? _host;

  Stream<AskedStep> get steps => _steps.stream;

  String _file(String path) => _fileAt?.call(path) ?? _at(path).toString();

  final _drawings = <String, Future<String>>{};

  Uri _at(String path) => _base.resolve(path);

  String mediaUrl(String id) => _file('/api/files/$id');

  static String mediaIdOf(String url) => Uri.parse(url).pathSegments.last;

  Stream<HostPage> states() async* {
    var reached = false;
    var event = '';
    while (true) {
      try {
        final response = await _client.send(
          http.Request('GET', _at('/api/events')),
        );
        if (response.statusCode != 200) {
          throw Exception('The TV answered ${response.statusCode}');
        }
        connected?.call();
        final lines = response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter());
        await for (final line in lines) {
          if (line.startsWith('event: ')) event = line.substring(7);
          if (line.isEmpty) event = '';
          if (!line.startsWith('data: ')) continue;
          final data =
              decodeJson(line.substring(6), source: 'event stream') as Map;
          if (event == 'revision') {
            knownRevision = data['revision'] as int;
            continue;
          }
          if (event == 'step') {
            final step = Step.fromJson(data['step']);
            if (step != null) _steps.add((id: data['id'] as int, step: step));
            continue;
          }
          if (event == 'edit') {
            final entry = EditLogEntry.fromJson(data.cast<String, Object?>());
            knownRevision = max(knownRevision ?? 0, entry.revision);
            _editEntries.add(entry);
            continue;
          }
          yield await _state(data);
          reached = true;
        }
      } on NeedsPairing {
        rethrow;
      } on Object {
        if (!reached) rethrow;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  final _editEntries = StreamController<EditLogEntry>.broadcast();

  int? knownRevision;

  Stream<EditLogEntry> get editEntries => _editEntries.stream;

  Future<List<EditLogEntry>?> editEntriesAfter(int revision) async {
    final reply = await _ask('GET', '/api/edits/log?after=$revision') as Map;
    if (reply['entries'] case final List<Object?> entries) {
      return [
        for (final entry in entries)
          EditLogEntry.fromJson((entry! as Map).cast<String, Object?>()),
      ];
    }
    return null;
  }

  HostState _hostOf(Map<String, Object?> json) {
    final text = jsonEncode([for (final key in HostState.keys) json[key]]);
    if (text == _hostText) return _host!;
    _hostText = text;
    return _host = HostState.fromJson(json, fileAt: mediaUrl);
  }

  Future<HostPage> _state(Map<Object?, Object?> json) async {
    final providers = json['widgetProviders'] as List;
    final host = _hostOf(json.cast());
    return HostPage(
      nodes: await Future.wait([
        for (final Map node in json['nodes'] as List) _node(node),
      ]),
      config: host.config,
      visuals: [
        for (final Map visual in json['visuals'] as List)
          for (final Map? provider
              in visual['module'] == appWidgetModule.name ? providers : [null])
            (
              module: visual['module'] as String,
              label: provider == null
                  ? visual['label'] as String
                  : '${provider['app']}: ${provider['label']}',
              w: (visual['w'] as num).toDouble(),
              h: (visual['h'] as num).toDouble(),
              values: {
                ...?moduleNamed(visual['module'] as String)?.starter,
                'provider': ?provider?['id'],
              },
            ),
      ],
      packs: host.packs,
      secrets: host.secrets,
      secretsVersion: host.secretsVersion,
      widgetProviders: {
        for (final Map provider in providers)
          provider['id'] as String: '${provider['app']}: ${provider['label']}',
      },
      access: {
        if (json['access'] case final Map<Object?, Object?> allowed)
          for (final access in Access.values)
            if (allowed[access.name] case final bool held) access: held,
      },
      nowPlaying: switch (json['nowPlaying']) {
        final Map playing => NowPlaying(
          packageName: playing['package'] as String,
          appLabel: playing['app'] as String,
          title: playing['title'] as String?,
          artist: playing['artist'] as String?,
          artPath: switch (playing['art']) {
            final String art => _at(art).toString(),
            _ => null,
          },
          playing: playing['playing'] == true,
        ),
        _ => null,
      },
      update: UpdateState.fromJson(json['update']),
    );
  }

  Future<Node> _node(Map<Object?, Object?> json) async {
    final node = Node.fromJson(json);
    final icon = node.data[NodePicture.icon];
    if (icon is! String) return node;
    return node.withData({
      NodePicture.icon: node.data[NodePicture.shape] == NodePicture.lineArt
          ? await _drawings.putIfAbsent(
              icon,
              () async => (await _client.get(_at(icon))).body,
            )
          : _at(icon).toString(),
    });
  }

  static Exception _refused(int status, String body) {
    try {
      if (decodeJson(body, source: 'reply') case {
        'error': final String error,
      }) {
        return HostRefused(status, error);
      }
    } on FormatException {
      return Exception('The TV answered $status');
    }
    return Exception('The TV answered $status');
  }

  Future<http.Response> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final request = http.Request(method, _at(path));
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode != 200) {
      throw _refused(response.statusCode, utf8.decode(response.bodyBytes));
    }
    return response;
  }

  Future<Object?> _ask(String method, String path, [Object? body]) async {
    final response = await _send(method, path, body);
    return decodeJson(utf8.decode(response.bodyBytes), source: 'reply');
  }

  Future<String> pair(String code, String label) async {
    final response = await _send('POST', '/api/pair', {
      'code': code,
      'label': label,
    });
    return SessionClient.tokenIn(response.headers) ?? '';
  }

  Future<List<String>> sendReport(DeviceReport report) async {
    final reply = await _ask('PUT', '/api/client', report.toJson()) as Map;
    return (reply['missing'] as List).cast<String>();
  }

  Future<void> sendPicture(String name, Uint8List bytes) async {
    final request = http.Request('PUT', _at('/api/client/picture?name=$name'))
      ..bodyBytes = bytes;
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode != 200) {
      throw _refused(response.statusCode, response.body);
    }
  }

  Future<void> stepFinished(int id, {String? message, String? error}) => _ask(
    'POST',
    '/api/client/step',
    {'id': id, 'message': message, 'error': error},
  );

  void close() {
    _client.close();
    _editEntries.close();
    _steps.close();
  }

  Future<List<Map<String, Object?>>> devices() async {
    final reply = await _ask('GET', '/api/devices') as Map;
    return [
      for (final device in reply['devices'] as List)
        (device as Map).cast<String, Object?>(),
    ];
  }

  Future<void> revoke(String id) => _ask('DELETE', '/api/devices${_id(id)}');

  static String _id(String id) => '?id=${Uri.encodeQueryComponent(id)}';

  static Map<String, Object?> withMediaIds(Map<String, Object?> changed) => {
    ...changed,
    if (changed['wallpapers'] case final List<Object?> wallpapers)
      'wallpapers': [for (final url in wallpapers) mediaIdOf(url as String)],
  };

  Future<String> upload(SendFile send, {bool wallpaper = false}) async {
    final reply = await _sendFile(
      send,
      '/api/files?as=${wallpaper ? 'wallpaper' : 'picture'}',
    );
    return mediaUrl(reply['id'] as String);
  }

  Future<List<MediaFile>> media() async => [
    for (final Map file in (await _ask('GET', '/api/files') as Map)['files'])
      (
        id: file['id'] as String,
        url: mediaUrl(file['id'] as String),
        bytes: (file['bytes'] as num).toInt(),
        used: file['used'] == true,
      ),
  ];

  Future<void> deleteMedia(String id) => _ask('DELETE', '/api/files${_id(id)}');

  Future<int> deleteUnusedMedia() async =>
      ((await _ask('DELETE', '/api/files') as Map)['deleted'] as num).toInt();

  String packPicture(String picture) =>
      _file('/api/packs/${picture.substring(NodePicture.inPack.length)}');

  Future<void> send(Map<String, Object?> request) =>
      _ask('POST', '/api/send', request);

  Future<Uint8List?> packFile(Pack pack, String path) async {
    final reply = await _client.get(_at('/api/packs/${pack.id}/$path'));
    return reply.statusCode == 200 ? reply.bodyBytes : null;
  }

  Future<String> installPack(SendFile send) async {
    final reply = await _sendFile(send, '/api/packs');
    return reply['id'] as String;
  }

  Future<Map<Object?, Object?>> checkPack(SendFile send) =>
      _sendFile(send, '/api/packs?check=true');

  Future<Map<Object?, Object?>> _sendFile(SendFile send, String path) async {
    final reply = await send('POST', _at(path), headers: SessionClient.headers);
    _client.check(reply.status);
    if (reply.status != 200) throw _refused(reply.status, reply.body);
    return decodeJson(reply.body, source: 'reply') as Map;
  }

  Future<void> removePack(String id) => _ask('DELETE', '/api/packs${_id(id)}');

  Future<void> setSecret(String pack, String key, Object value) => _ask(
    'PUT',
    '/api/secret?pack=${Uri.encodeQueryComponent(pack)}'
        '&key=${Uri.encodeQueryComponent(key)}',
    {'value': value},
  );

  Future<void> clearSecret(String pack, String key) => _ask(
    'DELETE',
    '/api/secret?pack=${Uri.encodeQueryComponent(pack)}'
        '&key=${Uri.encodeQueryComponent(key)}',
  );

  Future<Object?> sourceValue(String id) async =>
      (await _ask('GET', '/api/fetch${_id(id)}') as Map)['value'];

  Future<void> forgetSourceValue(String id) =>
      _ask('DELETE', '/api/fetch${_id(id)}');

  Future<String?> step(Step step) async =>
      (await _ask('POST', '/api/act', step.toJson()) as Map)['message']
          as String?;

  Future<int> runEdit(Map<String, Object?> edit, {int? basedOn}) =>
      _revision('/api/edits', {...edit, 'basedOn': ?basedOn});

  Future<int> undoEdit() => _revision('/api/edits/undo');

  Future<int> redoEdit() => _revision('/api/edits/redo');

  Future<int> _revision(String path, [Object? body]) async {
    try {
      return (await _ask('POST', path, body) as Map)['revision'] as int;
    } on HostRefused catch (refused) {
      if (refused.status == 409) throw EditRefused(refused.message);
      rethrow;
    }
  }

  Future<List<FieldHit>> fieldOptions(String packId, String key, String text) =>
      _hitsAt(
        '/api/field-options?pack=${Uri.encodeQueryComponent(packId)}'
        '&key=${Uri.encodeQueryComponent(key)}'
        '&q=${Uri.encodeQueryComponent(text)}',
      );

  Future<List<FieldHit>> premadeFieldOptions(String fieldId, String text) =>
      _hitsAt(
        '/api/field-options?field=${Uri.encodeQueryComponent(fieldId)}'
        '&q=${Uri.encodeQueryComponent(text)}',
      );

  Future<List<FieldHit>> _hitsAt(String path) async {
    final reply = await _ask('GET', path) as Map;
    return [
      for (final Map option in reply['options'] as List)
        (
          title: option['title'] as String,
          group: option['group'] as String,
          value: option['value'],
        ),
    ];
  }
}
