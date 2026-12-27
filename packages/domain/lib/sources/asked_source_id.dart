import 'dart:convert';

class AskedSourceId {
  const AskedSourceId(this.pack, this.source, this.args);

  final String pack, source;
  final Map<String, Object?> args;

  static AskedSourceId? parse(String text) {
    final hash = text.indexOf('#');
    final name = hash < 0
        ? const <String>[]
        : text.substring(0, hash).split(':');
    if (name.length != 2) return null;
    try {
      return switch (jsonDecode(text.substring(hash + 1))) {
        final Map<String, Object?> args => AskedSourceId(
          name[0],
          name[1],
          args,
        ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  String get text => '$pack:$source#${jsonEncode(args)}';
}
