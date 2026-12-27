import 'package:openlauncher/core/components/device_endpoints.dart';
import 'package:openlauncher/core/endpoints/source_endpoint.dart';
import 'package:openlauncher/core/overlays/overlay_endpoints.dart';
import 'package:openlauncher/core/updates/update_endpoints.dart';
import 'package:openlauncher/core/values/clock_endpoint.dart';

final Map<String, SourceEndpoint> sourceEndpointRegistry = {
  ...deviceEndpoints,
  ...clockEndpoints,
  ...updateEndpoints,
  ...overlayEndpoints,
};
