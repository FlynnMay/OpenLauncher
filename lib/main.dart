import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/app.dart';
import 'package:openlauncher/host/local_host.dart';

void main() {
  runApp(ProviderScope(overrides: localHost, child: const OpenLauncherApp()));
}
