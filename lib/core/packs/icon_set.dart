import 'package:flutter/foundation.dart';

typedef Glyph = ({int code, int category, String words});

typedef IconRef = ({String set, String name});

@immutable
class IconSet {
  const IconSet({
    required this.id,
    required this.name,
    required this.font,
    required this.icons,
    this.categories = const [],
    this.family = '',
  });

  final String id, name;

  final String font;

  final List<String> categories;

  final Map<String, Glyph> icons;

  final String family;

  static IconSet? fromJson(String id, Object? json) {
    if (json case {
      'font': final String font,
      'icons': final Map<Object?, Object?> icons,
    }) {
      return IconSet(
        id: id,
        name: switch (json['name']) {
          final String name when name.isNotEmpty => name,
          _ => id,
        },
        font: font,
        categories: [
          if (json['categories'] case final List<Object?> categories)
            for (final category in categories) '$category',
        ],
        icons: {
          for (final MapEntry(key: name, value: glyph) in icons.entries)
            if (name is String)
              if (glyph case [final int code, ...final rest])
                name: (
                  code: code,
                  category: switch (rest) {
                    [final int category, ...] => category,
                    _ => -1,
                  },
                  words: switch (rest) {
                    [_, final String words, ...] => words,
                    _ => '',
                  },
                ),
        },
      );
    }
    return null;
  }

  IconSet loadedAs(String family) => IconSet(
    id: id,
    name: name,
    font: font,
    icons: icons,
    categories: categories,
    family: family,
  );

  String ref(String icon) => '$id:$icon';

  List<String> search(String query, {int? category}) {
    final terms = query
        .toLowerCase()
        .split(RegExp('[^a-z0-9]+'))
        .where((term) => term.isNotEmpty)
        .toList();
    final named = <String>[], described = <String>[];
    for (final MapEntry(key: name, value: glyph) in icons.entries) {
      if (category != null && glyph.category != category) continue;
      if (terms.every(name.contains)) {
        named.add(name);
      } else if (terms.every(
        (term) => name.contains(term) || glyph.words.contains(term),
      )) {
        described.add(name);
      }
    }
    return named..addAll(described);
  }
}

IconRef? iconRef(Object? value) {
  if (value is! String) return null;
  final at = value.indexOf(':');
  if (at <= 0 || at == value.length - 1) return null;
  return (set: value.substring(0, at), name: value.substring(at + 1));
}
