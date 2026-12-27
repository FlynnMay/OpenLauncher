import 'dart:async';
import 'dart:convert';

import 'package:openlauncher_domain/actions/step.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:shelf/shelf.dart';

class StatePublisher {
  StatePublisher(this._currentRevision);

  final int Function() _currentRevision;

  final _events = StreamController<String>.broadcast();
  final _steps = StreamController<({String session, String event})>.broadcast();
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

  void publishStep(String session, int id, Step step) => _steps.add((
    session: session,
    event:
        'event: step\ndata: ${jsonEncode({'id': id, 'step': step.toJson()})}\n\n',
  ));

  void close() {
    _events.close();
    _steps.close();
  }

  Response serverSentEventsResponse(String session) {
    late final StreamController<List<int>> out;
    StreamSubscription<String>? events;
    StreamSubscription<void>? steps;
    Timer? keepAlive;
    void send(String text) => out.add(utf8.encode(text));
    out = StreamController(
      onListen: () {
        send(
          'event: revision\ndata: ${jsonEncode({'revision': _currentRevision()})}\n\n',
        );
        if (_latestStateEvent case final state?) send(state);
        events = _events.stream.listen(send);
        steps = _steps.stream
            .where((step) => step.session == session)
            .listen((step) => send(step.event));
        keepAlive = Timer.periodic(
          const Duration(seconds: 20),
          (_) => send(': keep-alive\n\n'),
        );
      },
      onCancel: () {
        keepAlive?.cancel();
        steps?.cancel();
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
