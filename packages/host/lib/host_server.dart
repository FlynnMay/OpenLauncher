import 'dart:io';

import 'package:openlauncher_host/json_file.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

class HostServer {
  HostServer._(this._server);

  static Future<HostServer?> start(
    Handler handler, {
    int port = preferredPort,
  }) async {
    for (var tried = port; tried < port + 10; tried++) {
      try {
        return HostServer._(
          await shelf_io.serve(handler, InternetAddress.anyIPv4, tried),
        );
      } on SocketException catch (error) {
        hostLog('Host: port $tried unavailable: $error');
      }
    }
    return null;
  }

  final HttpServer _server;

  static const preferredPort = 8080;

  int get port => _server.port;

  Future<void> close() => _server.close(force: true);

  Future<Uri?> url() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback) {
          return Uri(scheme: 'http', host: address.address, port: port);
        }
      }
    }
    return null;
  }
}
