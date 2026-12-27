import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
class OpenOverlay {
  const OpenOverlay(
    this.id, {
    this.dim = 0,
    this.blur = 0,
    this.modal = false,
    this.opener,
  });

  final String id;

  final double dim;

  final double blur;

  final bool modal;

  final FocusNode? opener;
}

final overlaysProvider = NotifierProvider<Overlays, List<OpenOverlay>>(
  Overlays.new,
);

class Overlays extends Notifier<List<OpenOverlay>> {
  final _asked = <String, OpenOverlay>{};

  @override
  List<OpenOverlay> build() => const [];

  void open(OpenOverlay overlay) => state = [
    for (final open in state)
      if (open.id != overlay.id) open,
    overlay,
  ];

  void opened(String id, OpenOverlay otherwise) =>
      open(_asked.remove(id) ?? otherwise);

  void ask(OpenOverlay overlay) => _asked[overlay.id] = overlay;

  void remove(String id) {
    if (state.every((open) => open.id != id)) return;
    state = [
      for (final open in state)
        if (open.id != id) open,
    ];
  }
}
