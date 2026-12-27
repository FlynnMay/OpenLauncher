import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_domain/packs/pack.dart';
import 'package:openlauncher_engine/kernel/action_runner.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_links/file_proxy.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_links/network_link.dart';
import 'package:openlauncher_links/session_client.dart';

typedef HostAddress = ({Uri uri, String token});

Future<HostAddress> pairWithHost(Uri uri, String code, String label) async {
  final client = HostClient(base: uri);
  try {
    return (uri: uri, token: await client.pair(code, label));
  } finally {
    client.close();
  }
}

Future<List<Override>> remoteHost(HostAddress host) async {
  final session = SessionClient.withToken(host.token);
  final proxy = await FileProxy.start(session, host.uri);
  return [
    hostLinkProvider.overrideWith((ref) {
      final link = RemoteLink(
        HostClient(client: session, base: host.uri, fileAt: proxy.at),
        proxy,
      );
      final steps = link.steps.listen((asked) async {
        String? message, error;
        try {
          message = await ref.container
              .read(actionRunnerProvider)
              .run(asked.step);
        } on Object catch (failure) {
          error = '$failure';
        }
        await link.answer(asked.id, message: message, error: error);
      });
      ref.onDispose(steps.cancel);
      ref.onDispose(link.close);
      return link;
    }),
  ];
}

class RemoteLink extends NetworkLink {
  factory RemoteLink(HostClient api, FileProxy proxy) {
    final first = Completer<HostPage>();
    return RemoteLink._(api, proxy, first).._follow();
  }

  RemoteLink._(HostClient api, this._proxy, this._first)
    : _host = api,
      super(api, () => _first.future);

  final HostClient _host;
  final FileProxy _proxy;
  final Completer<HostPage> _first;
  final _uploaded = <String, String>{};
  StreamSubscription<HostPage>? _pages;
  Timer? _retry;
  DeviceReport? _latest;
  DeviceReport? _current;
  final _drawings = <String, Future<String?>>{};
  bool _sending = false;
  bool _closed = false;

  Stream<AskedStep> get steps => _host.steps;

  Future<void> answer(int id, {String? message, String? error}) async {
    try {
      await _host.stepFinished(id, message: message, error: error);
    } on Object catch (failure) {
      Zone.current.print('The host was not told of a step: $failure');
    }
  }

  void _follow() {
    if (_closed) return;
    _pages = _host.states().listen(
      (page) {
        if (!_first.isCompleted) _first.complete(page);
        hear(page.host);
      },
      onError: (Object _) => _retryLater(_follow),
      cancelOnError: true,
    );
    _host.connected = () {
      _latest ??= _current;
      unawaited(_send());
    };
  }

  void _retryLater(void Function() what) {
    if (_closed) return;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 3), what);
  }

  @override
  void report(DeviceReport report) {
    _current = _latest = report;
    unawaited(_send());
  }

  @override
  Future<String?> packPicture(String picture) => picture.endsWith('.svg')
      ? _drawings[picture] ??= _drawing(picture)
      : super.packPicture(picture);

  Future<String?> _drawing(String picture) async {
    final path = picture.substring(NodePicture.inPack.length);
    final slash = path.indexOf('/');
    final bytes = await _host.packFile(
      Pack(id: path.substring(0, slash), name: ''),
      path.substring(slash + 1),
    );
    return bytes == null ? null : utf8.decode(bytes);
  }

  @override
  void close() {
    _closed = true;
    _retry?.cancel();
    unawaited(_pages?.cancel());
    unawaited(_proxy.close());
    _host.close();
    super.close();
  }

  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    try {
      while (_latest != null && !_closed) {
        final next = _latest!;
        _latest = null;
        await _sendWithPictures(next);
      }
    } on Object catch (error) {
      Zone.current.print('The host did not take the report: $error');
    } finally {
      _sending = false;
    }
  }

  Future<void> _sendWithPictures(DeviceReport report) async {
    final names = <String, String>{};
    for (final picture in report.pictures) {
      names[picture] = await _nameFor(picture);
    }
    final named = report.withPictures(
      icon: (_, picture) => names[picture],
      cover: (picture) => names[picture],
    );
    final missing = await _host.sendReport(named);
    if (missing.isEmpty) return;
    final files = {
      for (final MapEntry(key: path, value: name) in names.entries)
        ?DeviceReport.uploadName(name): path,
    };
    for (final name in missing) {
      await _host.sendPicture(name, await File(files[name]!).readAsBytes());
    }
    await _host.sendReport(named);
  }

  Future<String> _nameFor(String picture) async {
    if (picture.startsWith('<')) return picture;
    if (_proxy.pathOf(picture) case final path?) {
      return path.startsWith('/api/packs/')
          ? '${NodePicture.inPack}${path.substring('/api/packs/'.length)}'
          : NodePicture.file(path.split('/').last);
    }
    final kept = _uploaded[picture];
    if (kept != null) return kept;
    final file = File(picture);
    if (!await file.exists()) return '';
    final name = '${sha1.convert(await file.readAsBytes())}';
    return _uploaded[picture] = DeviceReport.upload(name);
  }
}
