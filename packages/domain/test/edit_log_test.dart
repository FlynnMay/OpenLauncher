import 'package:openlauncher_domain/edits/edits.dart';
import 'package:test/test.dart';

EditLogEntry _record(EditLog log, String session) => log.record(
  session: session,
  cause: EditCause.run,
  edit: Edit([
    const SliceEdit(DocumentAddress(), [AddScreen(id: 'tv')]),
  ]).toJson(),
);

void main() {
  test('counts what is recorded and tells listeners', () {
    final log = EditLog();
    final heard = <int>[];
    log.added.listen((entry) => heard.add(entry.revision));
    _record(log, 'one');
    _record(log, 'two');
    expect(log.revision, 2);
    expect(heard, [1, 2]);
  });

  test('says what came after a revision, oldest first', () {
    final log = EditLog();
    for (var i = 0; i < 4; i++) {
      _record(log, 'one');
    }
    expect([for (final entry in log.after(2)!) entry.revision], [3, 4]);
    expect(log.after(4), isEmpty);
  });

  test('says when what was missed is no longer kept', () {
    final log = EditLog(limit: 3);
    for (var i = 0; i < 5; i++) {
      _record(log, 'one');
    }
    expect([for (final entry in log.after(2)!) entry.revision], [3, 4, 5]);
    expect(log.after(1), isNull);
  });

  test('an entry is the same when sent as JSON', () {
    final entry = EditLogEntry(
      revision: 7,
      session: 'phone',
      cause: EditCause.undo,
      edit: Edit([
        const SliceEdit(ScreenAddress('tv'), [RemoveScreen()]),
      ]).toJson(),
    );
    expect(EditLogEntry.fromJson(entry.toJson()).toJson(), entry.toJson());
  });
}
