import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_engine/areas/overlays/overlay_service.dart';
import 'package:openlauncher_engine/areas/screens/screen_state.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/document.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';

class ScreenService {
  ScreenService(this._ref);

  final Ref _ref;

  Future<String?> open(String id) async {
    if (await _screenNamed(id) == null) return 'There is no screen "$id".';
    if (_screens.open(id)) _closeOverlays();
    return null;
  }

  String? back() {
    if (!_screens.back()) return 'There is no screen before.';
    _closeOverlays();
    return null;
  }

  ShownScreen get _screens => _ref.read(shownScreensProvider.notifier);

  void _closeOverlays() => _ref.read(overlayServiceProvider).closeAll();

  Future<void> _change(void Function(Document doc) how) async => _ref
      .read(hostLinkProvider)
      .change(await _ref.read(documentProvider.future), how);

  Future<String?> add({String? id, String name = ''}) async {
    String? free;
    await _change((doc) => free = doc.addScreen(id: id, label: name));
    return 'Screen "$free" was added.';
  }

  Future<String?> remove({String? id}) async {
    final screen = await _screenNamed(id);
    if (screen == null) return noSuchScreen;
    try {
      await _change((doc) => doc.screen(screen.id).remove());
    } on EditRefused catch (refused) {
      return refused.message;
    }
    return 'Screen "${screen.id}" was removed.';
  }

  Future<String?> rename({String? id, required String name}) async {
    final screen = await _screenNamed(id);
    if (screen == null) return noSuchScreen;
    await _change((doc) => doc.screen(screen.id).rename(name));
    return null;
  }

  Future<String?> duplicate({String? id}) async {
    final original = await _screenNamed(id);
    if (original == null) return noSuchScreen;
    String? copyId;
    await _change((doc) => copyId = doc.screen(original.id).duplicate());
    return 'Screen "$copyId" was added.';
  }

  Future<String?> startup({String? id, bool? remember}) async {
    if (id != null && await _screenNamed(id) == null) {
      return 'There is no screen "$id".';
    }
    await _change((doc) => doc.startup(screenId: id, remember: remember));
    return null;
  }

  Future<Layout> _layout() async =>
      (await _ref.read(configProvider.future)).layout;

  Future<Screen?> _screenNamed(String? id) async => id == null
      ? _ref.read(currentScreenProvider)
      : (await _layout()).screen(id);
}

final screenServiceProvider = Provider<ScreenService>(ScreenService.new);
