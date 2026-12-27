import 'package:flutter_riverpod/flutter_riverpod.dart';

enum EditorMode { edit, test, remote }

final editorModeProvider = NotifierProvider<EditorModeChoice, EditorMode>(
  EditorModeChoice.new,
);

class EditorModeChoice extends Notifier<EditorMode> {
  @override
  EditorMode build() => EditorMode.edit;

  void choose(EditorMode mode) => state = mode;
}
