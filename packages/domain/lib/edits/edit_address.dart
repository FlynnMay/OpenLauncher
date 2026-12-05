import 'package:openlauncher_domain/edits/edit.dart';
import 'package:openlauncher_domain/json/json_read.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// Where in a document an edit is done; made by its handles.
sealed class EditAddress {
  const EditAddress();

  /// Reads what [toJson] wrote. Throws [EditRefused] for anything else.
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

/// The whole document.
class DocumentAddress extends EditAddress {
  const DocumentAddress();

  @override
  Json toJson() => {'document': true};

  @override
  bool operator ==(Object other) => other is DocumentAddress;

  @override
  int get hashCode => 0;
}

/// A prefab's root or [child], as [variant] overrides it if given.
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

/// A node on the screens, or an instance's child; ids may hold `/`.
class NodeAddress extends EditAddress {
  const NodeAddress(this.path);

  /// A node and a child of its prefab.
  NodeAddress.child(String nodeId, String child) : path = '$nodeId/$child';

  /// The node id, or the node id and the child's id after a `/`.
  final String path;

  @override
  Json toJson() => {'node': path};

  @override
  bool operator ==(Object other) => other is NodeAddress && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// A screen as a whole: its label, its place among the screens.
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
