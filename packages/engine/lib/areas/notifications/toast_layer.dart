import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_engine/areas/updates/update_controller.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/config.dart';

final notificationsProvider = StreamProvider<AppNotification>(
  (ref) =>
      ref.watch(capabilitiesProvider).notifications?.notifications ??
      const Stream.empty(),
);

class ToastLayer extends ConsumerStatefulWidget {
  const ToastLayer({super.key});

  @override
  ConsumerState<ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends ConsumerState<ToastLayer> {
  static const _maxWaiting = 5;

  final _waiting = Queue<AppNotification>();
  AppNotification? _showing;
  Timer? _timer;

  ToastOptions get _options =>
      ref.read(configProvider).value?.toasts ?? const ToastOptions();

  void _add(AppNotification notification, {bool own = false}) {
    if (!own && !_options.enabled) return;
    _waiting.add(notification);
    while (_waiting.length > _maxWaiting) {
      _waiting.removeFirst();
    }
    if (_showing == null) _next();
  }

  void _next() {
    _timer?.cancel();
    setState(() => _showing = _waiting.isEmpty ? null : _waiting.removeFirst());
    if (_showing != null) {
      _timer = Timer(Duration(seconds: _options.seconds), _next);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notificationsProvider, (_, next) {
      if (next case AsyncData(:final value)) _add(value);
    });
    ref.listen(
      updateStateProvider.select(
        (update) => update.available ? update.latest : null,
      ),
      (_, version) {
        final mode = ref.read(configProvider).value?.updates.mode;
        if (version == null || mode != UpdateMode.notify) return;
        _add(
          AppNotification(
            packageName: '',
            appLabel: 'OpenLauncher',
            title: 'Update available',
            text: 'Version $version can be installed from Settings.',
          ),
          own: true,
        );
      },
    );
    final position =
        ref.watch(configProvider).value?.toasts.position ??
        ToastPosition.topRight;
    final showing = _showing;
    return IgnorePointer(
      child: Align(
        alignment: switch (position) {
          ToastPosition.topLeft => Alignment.topLeft,
          ToastPosition.topRight => Alignment.topRight,
          ToastPosition.bottomLeft => Alignment.bottomLeft,
          ToastPosition.bottomRight => Alignment.bottomRight,
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 27),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: showing == null
                ? const SizedBox.shrink()
                : _Toast(key: ObjectKey(showing), notification: showing),
          ),
        ),
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({super.key, required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final title = notification.title, text = notification.text;
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xF21A1C23),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            notification.appLabel,
            style: theme.labelSmall?.copyWith(color: Colors.white60),
          ),
          if (title != null && title.isNotEmpty)
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.titleSmall,
            ),
          if (text != null && text.isNotEmpty)
            Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.bodySmall?.copyWith(color: Colors.white70),
            ),
        ],
      ),
    );
  }
}
