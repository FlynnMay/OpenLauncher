import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_state.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

class OverlayService {
  OverlayService(this._ref);

  final Ref _ref;

  Future<String?> open({
    required String? id,
    double? dim,
    double? blur,
    bool? modal,
  }) async {
    final node = id == null ? null : _find(id);
    if (node == null) {
      debugPrint('overlay/open: no node "$id" on this screen');
      return null;
    }
    final overlay = OpenOverlay(
      node.id,
      dim: dim == null ? node.overlayDim : dim.clamp(0, 100) / 100,
      blur: (blur ?? node.overlayBlur)
          .clamp(0, OverlayModule.maxBlur)
          .toDouble(),
      modal: modal ?? node.overlayModal,
      opener: FocusManager.instance.primaryFocus,
    );
    if (node.isOverlay) {
      _askHost(node, overlay);
    } else {
      _overlays.open(overlay);
    }
    return null;
  }

  Future<String?> close({String? id, String? component}) async {
    closeOverlay(id == null ? _around(component) : _find(id)?.id ?? id);
    return null;
  }

  void closeOverlay([String? id]) {
    final gone = id ?? _ref.read(overlaysProvider).lastOrNull?.id;
    if (gone == null) return;
    _overlays.remove(gone);
    if (_ref.read(runtimeVarsProvider)[gone]?[openVar] == true) {
      _ref.read(runtimeVarsProvider.notifier).set(gone, openVar, false);
    }
  }

  void closeAll() {
    for (final open in [..._ref.read(overlaysProvider).reversed]) {
      closeOverlay(open.id);
    }
  }

  Overlays get _overlays => _ref.read(overlaysProvider.notifier);

  Node? _find(String id) => _ref.read(currentScreenProvider)?.find(id);

  void _askHost(Node node, OpenOverlay overlay) {
    _overlays.ask(overlay);
    _ref.read(runtimeVarsProvider.notifier).set(node.id, openVar, true);
  }

  String? _around(String? component) {
    if (component == null) return null;
    for (final open in _ref.read(overlaysProvider).reversed) {
      if (_find(open.id)?.all.any((node) => node.id == component) ?? false) {
        return open.id;
      }
    }
    return null;
  }
}

final overlayServiceProvider = Provider<OverlayService>(OverlayService.new);
