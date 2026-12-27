import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_host/json_file.dart';
import 'package:openlauncher_links/local_host.dart';
import 'package:openlauncher_links/remote_host.dart';
import 'package:path_provider/path_provider.dart';

class HostChoice {
  static final _file = JsonFile(getApplicationSupportDirectory, 'host.json');

  static Future<HostAddress?> load() async {
    final json = jsonStringKeyed(await _file.read());
    final uri = Uri.tryParse('${json['address'] ?? ''}');
    final token = json['token'];
    return uri == null || uri.host.isEmpty || token is! String
        ? null
        : (uri: uri, token: token);
  }

  static Future<void> save(HostAddress? host) => _file.write({
    if (host != null) ...{'address': '${host.uri}', 'token': host.token},
  });

  static Future<List<Override>> overrides(HostAddress? host) async =>
      host == null ? localHost : remoteHost(host);
}

class HostDialog extends StatefulWidget {
  const HostDialog({super.key, required this.current});

  final HostAddress? current;

  static Future<void> show(BuildContext context) async {
    final current = await HostChoice.load();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => HostDialog(current: current),
    );
  }

  @override
  State<HostDialog> createState() => _HostDialogState();
}

class _HostDialogState extends State<HostDialog> {
  late final _address = TextEditingController(
    text: '${widget.current?.uri ?? 'http://'}',
  );
  final _code = TextEditingController();
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  void _next() => primaryFocus?.nextFocus();

  void _previous() => primaryFocus?.previousFocus();

  Future<void> _connect() async {
    final uri = Uri.tryParse(_address.text.trim());
    if (uri == null || uri.host.isEmpty) {
      setState(() => _message = 'That is not an address.');
      return;
    }
    setState(() => _busy = true);
    try {
      await _choose(
        await pairWithHost(uri, _code.text, Platform.localHostname),
      );
    } on Object catch (error) {
      setState(() => _message = '$error'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(HostAddress? host) async {
    await HostChoice.save(host);
    if (!mounted) return;
    setState(() => _message = 'Saved. It is used when the launcher restarts.');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Host'),
    content: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): _next,
        const SingleActivator(LogicalKeyboardKey.arrowUp): _previous,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(
            widget.current == null
                ? 'This TV keeps its own screens and settings.'
                : 'Screens and settings come from ${widget.current!.uri}.',
          ),
          TextField(
            controller: _address,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Address'),
          ),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Pairing code'),
          ),
          if (_message case final message?) Text(message),
        ],
      ),
    ),
    actions: [
      if (widget.current != null)
        TextButton(
          onPressed: _busy ? null : () => _choose(null),
          child: const Text('Use this TV'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: _busy ? null : _connect,
        child: const Text('Connect'),
      ),
    ],
  );
}
