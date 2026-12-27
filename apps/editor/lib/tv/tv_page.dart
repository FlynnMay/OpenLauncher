import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_editor/tv/auth.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_links/session_client.dart';

final hostClientProvider = Provider<HostClient>(
  (ref) => HostClient(
    onRefused: () => ref.read(pairingNeededProvider.notifier).refused(),
  ),
);

final hostPageProvider = StreamProvider<HostPage>(
  (ref) => ref.watch(hostClientProvider).states(),
  retry: (count, error) => error is NeedsPairing
      ? null
      : ProviderContainer.defaultRetry(count, error),
);
