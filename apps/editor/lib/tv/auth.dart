import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

final pairingNeededProvider = NotifierProvider<PairingNeeded, bool>(
  PairingNeeded.new,
);

class PairingNeeded extends Notifier<bool> {
  @override
  bool build() => ref.read(initialPairCodeProvider) != null;

  void refused() => state = true;

  void paired() => state = false;
}

final initialPairCodeProvider = Provider<String?>((_) => null);

List<Override> authOverrides() => [
  initialPairCodeProvider.overrideWithValue(
    Uri.splitQueryString(Uri.base.fragment)['pair'],
  ),
];
