import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:openlauncher/core/actions/actions.dart';
import 'package:openlauncher/core/commands/commands.dart';
import 'package:openlauncher/core/config/config.dart';
import 'package:openlauncher/core/layout/layout.dart';
import 'package:openlauncher/core/packs/packs.dart';
import 'package:openlauncher/core/updates/updates.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/editor/tv/auth.dart';
import 'package:openlauncher/platform/launcher_platform.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/json/json_decode.dart';

typedef VisualOffer = ({
  String module,
  String label,
  double w,
  double h,
  Map<String, Object?> values,
});

typedef MediaFile = ({String id, String url, int bytes, bool used});

class TvState {
  const TvState({
    required this.nodes,
    required this.config,
    required this.visuals,
    this.packs = const [],
    this.secrets = const {},
    this.packErrors = const {},
    this.widgetProviders = const {},
    this.access = const {},
    this.nowPlaying,
    this.update = const UpdateState(),
  });

  final List<Node> nodes;

  final LauncherConfig config;
  final List<VisualOffer> visuals;

  final List<Pack> packs;

  final Map<String, String> packErrors;

  final Map<String, Set<String>> secrets;

  final Map<String, String> widgetProviders;

  final Map<Access, bool> access;

  final NowPlaying? nowPlaying;

  final UpdateState update;
}

final tvApiProvider = Provider<TvApi>(
  (ref) => TvApi(
    onRefused: () => ref.read(pairingNeededProvider.notifier).refused(),
  ),
);

final tvStateProvider = StreamProvider<TvState>(
  (ref) => ref.watch(tvApiProvider).states(),
  retry: (count, error) => error is NeedsPairing
      ? null
      : ProviderContainer.defaultRetry(count, error),
);

class TvRefused implements Exception {
  const TvRefused(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => 'Exception: $message';
}

class TvApi {
  TvApi({http.Client? client, void Function()? onRefused})
    : _client = SessionClient(client ?? http.Client(), onRefused: onRefused);

  final SessionClient _client;

  final _base = Uri.base;

  final _drawings = <String, Future<String>>{};

  Uri _at(String path) => _base.resolve(path);

  String mediaUrl(String id) => _at('/api/media/$id').toString();

  static String mediaIdOf(String url) => Uri.parse(url).pathSegments.last;

  Stream<TvState> states() async* {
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
    final reply = await _ask('GET', '/api/commands/log?after=$revision') as Map;
    if (reply['entries'] case final List<Object?> entries) {
      return [
        for (final entry in entries)
          EditLogEntry.fromJson((entry! as Map).cast<String, Object?>()),
      ];
    }
    return null;
  }

  Future<TvState> _state(Map<Object?, Object?> json) async {
    final providers = json['widgetProviders'] as List;
    final config =
        LauncherConfig(layout: Layout.fromJson(json['layout'] as Map))
            .patched((json['config'] as Map).cast())
            .copyWith(ownLayout: json['ownLayout'] != false);
    return TvState(
      nodes: await Future.wait([
        for (final Map node in json['nodes'] as List) _node(node),
      ]),
      config: config.copyWith(
        wallpapers: [for (final id in config.wallpapers) mediaUrl(id)],
      ),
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
      packs: [
        if (json['packs'] case final List<Object?> packs)
          for (final pack in packs) ?Pack.fromJson(pack),
      ],
      packErrors: {
        if (json['packErrors'] case final Map<Object?, Object?> errors)
          for (final MapEntry(:key, :value) in errors.entries)
            if (key is String && value is String) key: value,
      },
      secrets: {
        if (json['secrets'] case final Map<Object?, Object?> secrets)
          for (final MapEntry(:key, :value) in secrets.entries)
            if (key is String && value is List)
              key: {...value.whereType<String>()},
      },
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
        return TvRefused(status, error);
      }
    } on FormatException {
      return Exception('The TV answered $status');
    }
    return Exception('The TV answered $status');
  }

  Future<Object?> _ask(String method, String path, [Object? body]) async {
    final request = http.Request(method, _at(path));
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode != 200) throw _refused(response.statusCode, text);
    return decodeJson(text, source: 'reply');
  }

  Future<void> pair(String code, String label) =>
      _ask('POST', '/api/pair', {'code': code, 'label': label});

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

  Future<String> upload(PickedFile file, {bool wallpaper = false}) async {
    final reply = await _sendFile(
      file,
      '/api/media?as=${wallpaper ? 'wallpaper' : 'picture'}',
    );
    return mediaUrl(reply['id'] as String);
  }

  Future<List<MediaFile>> media() async => [
    for (final Map file in (await _ask('GET', '/api/media') as Map)['files'])
      (
        id: file['id'] as String,
        url: mediaUrl(file['id'] as String),
        bytes: (file['bytes'] as num).toInt(),
        used: file['used'] == true,
      ),
  ];

  Future<void> deleteMedia(String id) => _ask('DELETE', '/api/media${_id(id)}');

  Future<int> deleteUnusedMedia() async =>
      ((await _ask('DELETE', '/api/media') as Map)['deleted'] as num).toInt();

  Future<Uint8List?> packFile(Pack pack, String path) async {
    final reply = await _client.get(_at('/api/packs/${pack.id}/$path'));
    return reply.statusCode == 200 ? reply.bodyBytes : null;
  }

  Future<String> installPack(PickedFile file) async {
    final reply = await _sendFile(file, '/api/packs');
    return reply['id'] as String;
  }

  Future<Map<Object?, Object?>> checkPack(PickedFile file) =>
      _sendFile(file, '/api/packs?check=true');

  Future<Map<Object?, Object?>> _sendFile(PickedFile file, String path) async {
    final reply = await file.send(
      'POST',
      _at(path),
      headers: SessionClient.headers,
    );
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

  Future<String?> step(Step step) async =>
      (await _ask('POST', '/api/act', step.toJson()) as Map)['message']
          as String?;

  Future<int> runEdit(Map<String, Object?> edit, {int? basedOn}) =>
      _revision('/api/commands', {...edit, 'basedOn': ?basedOn});

  Future<int> undoEdit() => _revision('/api/commands/undo');

  Future<int> redoEdit() => _revision('/api/commands/redo');

  Future<int> _revision(String path, [Object? body]) async {
    try {
      return (await _ask('POST', path, body) as Map)['revision'] as int;
    } on TvRefused catch (refused) {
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

class TvCommands implements Commands {
  const TvCommands(this._api, {this.onRan});

  final TvApi _api;

  final void Function()? onRan;

  @override
  Future<int> run(
    Edit edit, {
    String session = launcherSession,
    int? basedOn,
  }) async {
    final revision = await _api.runEdit(
      edit.toJson(),
      basedOn: basedOn ?? _api.knownRevision,
    );
    onRan?.call();
    return revision;
  }

  @override
  Future<int> undo({String session = launcherSession}) => _api.undoEdit();

  @override
  Future<int> redo({String session = launcherSession}) => _api.redoEdit();

  @override
  int get revision => _api.knownRevision ?? 0;

  @override
  Stream<EditLogEntry> get entries => _api.editEntries;

  @override
  Future<List<EditLogEntry>?> entriesAfter(int revision) =>
      _api.editEntriesAfter(revision);
}
