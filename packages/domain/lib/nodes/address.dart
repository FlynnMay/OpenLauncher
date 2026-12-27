const reservedWords = {'self', 'parent', 'root'};

bool isNodeId(String id) => _id.hasMatch(id);

bool isFreeName(String name) => !reservedWords.contains(name);

String? addressSegment(String segment) => switch (segment) {
  _ when isNodeId(segment) => segment,
  _ when !segment.contains("'") => "'$segment'",
  _ when !segment.contains('"') => '"$segment"',
  _ => null,
};

String? addressForId(String id) {
  final at = id.indexOf(':');
  if (at < 0) return addressSegment(id);
  final node = addressSegment(id.substring(at + 1));
  return node == null ? null : '${id.substring(0, at + 1)}$node';
}

class NodePath {
  const NodePath(this.segments, [this.module]);

  factory NodePath.parse(String root) {
    final parts = _Parts(root)..read();
    return NodePath(parts.segments, parts.module);
  }

  final List<String> segments;

  final String? module;

  String? get keyword =>
      segments.isNotEmpty && reservedWords.contains(segments.first)
      ? segments.first
      : null;

  String idOf(int count) => segments.take(count).join('/');

  bool get isWholeId =>
      segments.length == 1 && module == null && keyword == null;
}

final _id = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');

class _Parts {
  _Parts(this._text);

  final String _text;
  final segments = <String>[];
  String? module;
  final _current = StringBuffer();
  var _at = 0;

  void read() {
    while (_at < _text.length) {
      final char = _text[_at];
      if (_startsQuote(char)) {
        _quoted(char);
      } else if (char == '/') {
        _endSegment();
        _at++;
      } else if (char == '#') {
        _endSegment();
        module = _text.substring(_at + 1);
        return;
      } else {
        _current.write(char);
        _at++;
      }
    }
    _endSegment();
  }

  bool _startsQuote(String char) =>
      (char == "'" || char == '"') &&
      (_current.isEmpty || _current.toString().endsWith(':'));

  void _quoted(String quote) {
    final close = _text.indexOf(quote, _at + 1);
    final end = close == -1 ? _text.length : close;
    _current.write(_text.substring(_at + 1, end));
    _at = end + 1;
  }

  void _endSegment() {
    if (_current.isNotEmpty) segments.add(_current.toString());
    _current.clear();
  }
}
