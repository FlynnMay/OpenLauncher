import 'dart:async';
import 'dart:convert';

import 'package:openlauncher_domain/edits/edits.dart';
import 'package:shelf/shelf.dart';

class StatePublisher {
  StatePublisher(this._currentRevision);

  final int Function() _currentRevision;

  final _events = StreamController<String>.broadcast();
  String? _latestStateEvent;
  String? _latestEncodedState;

  void publish(Map<String, Object?> state) {
    final encoded = jsonEncode(state);
    if (encoded == _latestEncodedState) return;
    _latestEncodedState = encoded;
    _latestStateEvent = 'data: $encoded\n\n';
    _events.add(_latestStateEvent!);
  }

  void publishEdit(EditLogEntry entry) =>
      _events.add('event: edit\ndata: ${jsonEncode(entry.toJson())}\n\n');

  void close() => _events.close();

  Response serverSentEventsResponse() {
    late final StreamController<List<int>> out;
    StreamSubscription<String>? events;
    Timer? keepAlive;
    void send(String text) => out.add(utf8.encode(text));
    out = StreamController(
      onListen: () {
        send(
          'event: revision\ndata: ${jsonEncode({'revision': _currentRevision()})}\n\n',
        );
        if (_latestStateEvent case final state?) send(state);
        events = _events.stream.listen(send);
        keepAlive = Timer.periodic(
          const Duration(seconds: 20),
          (_) => send(': keep-alive\n\n'),
        );
      },
      onCancel: () {
        keepAlive?.cancel();
        return events?.cancel();
      },
    );
    return Response.ok(
      out.stream,
      headers: {
        'content-type': 'text/event-stream',
        'cache-control': 'no-cache',
      },
      context: {'shelf.io.buffer_output': false},
    );
  }
}
