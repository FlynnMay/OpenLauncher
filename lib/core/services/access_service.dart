import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/access/access.dart';
import 'package:openlauncher/platform/launcher_platform.dart';

class AccessService {
  AccessService(this._ref);

  final Ref _ref;

  Future<String?> change(Access access) async {
    try {
      await _ref.read(launcherPlatformProvider).changeAccess(access);
    } on PlatformException {
      return 'This TV has no screen for it\n'
          'It can be allowed from a computer instead. The OpenLauncher '
          'README says how.';
    }
    _ref.invalidate(accessProvider(access));
    return null;
  }
}

final accessServiceProvider = Provider<AccessService>(AccessService.new);
