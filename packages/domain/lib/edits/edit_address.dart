import 'package:openlauncher_domain/edits/edit.dart';
import 'package:openlauncher_domain/json/json_read.dart';

sealed class EditAddress {
  const EditAddress();

  factory EditAddress.fromJson(Object? json) => switch (json) {
    {'node': final String path} => NodeAddress(path),
    {'screen': final String id} => ScreenAddress(id),
    {'prefab': final String id} => PrefabAddress(
      id,
      variant: (json as Map)['variant'] as String?,
      child: json['child'] as String?,
    ),
    {'document': true} => const DocumentAddress(),
    _ => throw EditRefused('"$json" is not an address.'),
  };

  Json toJson();
}

class DocumentAddress extends EditAddress {
  const DocumentAddress();

  @override
  Json toJson() => {'document': true};

  @override
  bool operator ==(Object other) => other is DocumentAddress;

  @override
  int get hashCode => 0;
}

class PrefabAddress extends EditAddress {
  const PrefabAddress(this.prefabId, {this.variant, this.child});

  final String prefabId;
  final String? variant;
  final String? child;

  @override
  Json toJson() => {'prefab': prefabId, 'variant': ?variant, 'child': ?child};

  @override
  bool operator ==(Object other) =>
      other is PrefabAddress &&
      other.prefabId == prefabId &&
      other.variant == variant &&
      other.child == child;

  @override
  int get hashCode => Object.hash(prefabId, variant, child);
}

class NodeAddress extends EditAddress {
  const NodeAddress(this.path);

  NodeAddress.child(String nodeId, String child) : path = '$nodeId/$child';

  final String path;

  @override
  Json toJson() => {'node': path};

  @override
  bool operator ==(Object other) => other is NodeAddress && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

class ScreenAddress extends EditAddress {
  const ScreenAddress(this.screenId);

  final String screenId;

  @override
  Json toJson() => {'screen': screenId};

  @override
  bool operator ==(Object other) =>
      other is ScreenAddress && other.screenId == screenId;

  @override
  int get hashCode => screenId.hashCode;
}
