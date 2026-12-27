import 'package:openlauncher_domain/updates/update_options.dart';
import 'package:openlauncher_engine/areas/updates/update_source.dart';

const later = '99.0.0';

Release release(String version, {String notes = 'Fixes.'}) => Release(
  version: version,
  apk: Uri.parse('https://releases.test/openlauncher-$version.apk'),
  bytes: 4,
  notes: notes,
);

class FakeUpdateSource implements UpdateSource {
  FakeUpdateSource([this.found]);

  Release? found;

  Object? failure;
  int checks = 0;
  final downloaded = <String>[];
  bool discarded = false;

  @override
  Future<Release?> latest() async {
    checks++;
    if (failure case final failure?) throw failure;
    return found;
  }

  @override
  Future<String> download(
    Release release,
    void Function(double) onProgress,
  ) async {
    if (failure case final failure?) throw failure;
    onProgress(0.5);
    onProgress(1);
    downloaded.add(release.version);
    return '/cache/update.apk';
  }

  @override
  Future<void> discard() async => discarded = true;
}
