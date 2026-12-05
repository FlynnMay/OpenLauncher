import 'package:openlauncher_domain/edits/document.dart';
import 'package:openlauncher_domain/edits/slice_edit.dart';
import 'package:openlauncher_domain/json/json_read.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// What a [Document]'s handles did, as data to send, keep and undo.
class Edit {
  const Edit(this.sliceEdits);

  /// Reads what [toJson] wrote. An older edit's `type` key is ignored.
  factory Edit.fromJson(Object? json) => Edit([
    for (final one in jsonRequired<List<Object?>>(jsonObject(json), 'edits'))
      SliceEdit.fromJson(jsonObject(one)),
  ]);

  final List<SliceEdit> sliceEdits;

  bool get isEmpty => sliceEdits.isEmpty;

  /// A new document with this done; [document] is left as it was.
  Document applyTo(Document document) {
    var done = document;
    for (final one in sliceEdits) {
      done = one.apply(done).document;
    }
    return done;
  }

  /// The edit that puts [before] back after this has been done to it.
  Edit undoing(Document before) {
    var done = before;
    final inverse = <SliceEdit>[];
    for (final one in sliceEdits) {
      final result = one.apply(done);
      done = result.document;
      inverse.insertAll(0, result.inverse);
    }
    return Edit(inverse);
  }

  /// What this changes: two edits conflict only if their areas overlap.
  Set<String> get areas => {for (final one in sliceEdits) ...one.areas};

  Map<String, Object?> toJson() => {
    'edits': [for (final one in sliceEdits) one.toJson()],
  };
}

/// An edit that cannot be done to the document as it is.
class EditRefused implements Exception {
  const EditRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The area of an edit that may change any of the document.
const everywhere = '*';

/// The area of an edit to the screens as a whole; overlaps every node.
const wholeTree = 'tree';

/// Whether two sets of areas overlap: an area covers those inside it.
bool areasOverlap(Set<String> these, Set<String> those) => these.any(
  (one) => those.any((other) => _overlap(one, other) || _overlap(other, one)),
);

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

bool _overlap(String one, String other) =>
    one == everywhere ||
    one == other ||
    other.startsWith('$one/') ||
    one == wholeTree &&
        (other.startsWith('node:') || other.startsWith('screen:'));
