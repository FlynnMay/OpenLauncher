import 'dart:async';

import 'package:openlauncher_testing/repo.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  standInRepo();
  await testMain();
}
