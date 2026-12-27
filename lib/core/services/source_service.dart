import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher/core/services/http_service.dart';
import 'package:openlauncher/core/sources/source_request.dart';

class SourceService {
  SourceService(this._ref);

  final Ref _ref;

  Future<String?> fetchAgain(String? nodeId, String name) async {
    final pack = HttpService.packOf(nodeId);
    if (pack != null) await fetchSourceAgain(_ref, pack, name);
    return null;
  }
}

final sourceServiceProvider = Provider<SourceService>(SourceService.new);
