import 'dart:io';
import 'dart:typed_data';

import 'package:openlauncher_host/host.dart';
import 'package:openlauncher_host/host_server.dart';
import 'package:openlauncher_host/packs/pack_store.dart';
import 'package:path/path.dart' as p;

const _usage = '''
Runs an OpenLauncher host on its own.

  host <data folder> [--port 8080] [--assets <folder>] [--name <host name>]

--assets  the folder with "editor" and "packs" in it (default: ./assets)
--name    a name this host is reached by, besides its own addresses''';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first.startsWith('-')) {
    stderr.writeln(_usage);
    exitCode = 64;
    return;
  }
  final assets = _option(args, '--assets') ?? 'assets';
  final folder = Directory(args.first);
  await folder.create(recursive: true);
  final host = Host.inFolder(
    () async => folder,
    packs: _filesIn(p.join(assets, 'packs')),
    editorFiles: _filesIn(p.join(assets, 'editor')),
    hosts: {?_option(args, '--name')},
  );
  final port = int.tryParse(_option(args, '--port') ?? '');
  final server = await host.serve(port: port ?? HostServer.preferredPort);
  if (server == null) {
    stderr.writeln('No free port');
    exitCode = 1;
    return;
  }
  stdout.writeln('OpenLauncher host at ${await server.url()}');
  host.auth.pairing.changes.listen((code) {
    if (code != null) stdout.writeln('Pairing code: $code');
  });
  host.auth.pairing.open();
}

String? _option(List<String> args, String name) {
  final at = args.indexOf(name);
  return at < 0 || at + 1 >= args.length ? null : args[at + 1];
}

Bundle _filesIn(String folder) => (name) async {
  final file = File(p.join(folder, name));
  return await file.exists()
      ? Uint8List.fromList(await file.readAsBytes())
      : null;
};
