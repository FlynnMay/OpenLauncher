import 'dart:async';

import 'package:openlauncher_domain/edits/edits.dart';

const launcherSession = 'launcher';

abstract interface class Commands {
  Future<int> run(Edit edit, {String session = launcherSession, int? basedOn});

  int get revision;

  Future<int> undo({String session = launcherSession});

  Future<int> redo({String session = launcherSession});

  Stream<EditLogEntry> get entries;

  Future<List<EditLogEntry>?> entriesAfter(int revision);
}
