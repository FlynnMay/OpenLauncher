import 'dart:async';

import 'package:openlauncher_domain/edits/edits.dart';

/// Who runs edits that no editor sent.
const launcherSession = 'launcher';

/// The one way to run an [Edit] on the document. The web editor has its own,
/// which asks the TV to do it. Each returns the revision the document is at
/// after, and throws [EditRefused] if it cannot be done.
abstract interface class Commands {
  /// [session] is who can undo it; the editor's is the device it paired as.
  /// [basedOn] is the revision of the document the edit was made by looking
  /// at; it is refused if someone else has changed it since.
  Future<int> run(Edit edit, {String session = launcherSession, int? basedOn});

  /// How many edits have been done.
  int get revision;

  Future<int> undo({String session = launcherSession});

  Future<int> redo({String session = launcherSession});

  /// Each edit as it is done, by anyone.
  Stream<EditLogEntry> get entries;

  /// What was done after [revision], oldest first; null if some of it is no
  /// longer kept.
  Future<List<EditLogEntry>?> entriesAfter(int revision);
}
