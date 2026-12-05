import 'package:openlauncher_domain/edits/clip.dart';
import 'package:openlauncher_domain/edits/document.dart';
import 'package:openlauncher_domain/edits/edit.dart';
import 'package:openlauncher_domain/edits/edit_address.dart';
import 'package:openlauncher_domain/edits/module_edits.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/edits/slice_op.dart';
import 'package:openlauncher_domain/edits/tree_edits.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/layout/layout_mode.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:openlauncher_domain/tree/screen.dart';
import 'package:openlauncher_domain/tree/tree_ids.dart';
import 'package:openlauncher_domain/tree/tree_repair.dart';
import 'package:openlauncher_domain/validation/validation.dart';

part 'slice_targets.dart';

/// What applying an edit leaves: the document, and the edits that undo it,
/// in the order to apply them.
typedef SliceResult = ({Document document, List<SliceEdit> inverse});

/// Operations on one address, as data. The same code applies them wherever
/// they are sent: the editor to see the result, the TV to keep it.
class SliceEdit {
  const SliceEdit(this.address, this.ops);

  factory SliceEdit.fromJson(Json json) =>
      SliceEdit(EditAddress.fromJson(json['address']), [
        for (final op in jsonRequired<List<Object?>>(json, 'ops'))
          SliceOp.fromJson(jsonObject(op)),
      ]);

  final EditAddress address;
  final List<SliceOp> ops;

  /// [document] with the operations done, and the edits that undo them.
  /// Throws [EditRefused] if they cannot be done, or leave the layout
  /// broken in a way it was not.
  SliceResult apply(Document document) {
    final applier = _Applier(document);
    for (final op in ops) {
      applier.run(address, op);
    }
    final added = const LayoutValidator().problemsAdded(
      before: document.layout,
      after: applier.document.layout,
    );
    if (added.isNotEmpty) throw EditRefused(added.first.message);
    return (document: applier.document, inverse: applier.inverse);
  }

  Map<String, Object?> toJson() => {
    'address': address.toJson(),
    'ops': [for (final op in ops) op.toJson()],
  };

  /// What this changes, as areas: see [areasOverlap].
  Set<String> get areas => {for (final op in ops) ..._areasOf(address, op)};
}

Set<String> _areasOf(EditAddress address, SliceOp op) =>
    switch ((address, op)) {
      (_, SetLayout() || ResetLayout()) => {wholeTree},
      (DocumentAddress(), SetSetting(:final key)) => {'setting:$key'},
      (DocumentAddress(), SetEntry(:final key, :final entry)) => {
        'setting:$key/$entry',
      },
      (DocumentAddress(), _) => {wholeTree},
      (ScreenAddress(:final screenId), _) => {'screen:$screenId'},
      (PrefabAddress(:final prefabId), DeletePrefab() || RenameChild()) => {
        'prefab:$prefabId',
        wholeTree,
      },
      (PrefabAddress(:final prefabId), SavePrefab() || RevertPrefab()) => {
        'prefab:$prefabId',
      },
      (PrefabAddress(:final prefabId, :final child), _) => {
        child == null ? 'prefab:$prefabId' : 'prefab:$prefabId/$child',
      },
      (NodeAddress(:final path), MakePrefab(:final prefabId)) => {
        'node:$path',
        'prefab:$prefabId',
        wholeTree,
      },
      (NodeAddress(:final path), _) => {'node:$path'},
    };

/// The setting the user's own prefabs are kept in.
const prefabsSetting = 'prefabs';

/// Why a variant cannot change what the prefab is made of.
const variantsShareStructure =
    'Variants share the prefab\'s structure, variables and actions. Switch '
    'to the default variant to change them.';

const noSuchScreen = 'There is no such screen.';

const _nothingThere = 'There is nothing there to change.';
const _overridesOnly =
    'Only values can be changed there, since the prefab owns its modules.';

/// Does operations one at a time to a document, keeping what undoes them.
class _Applier {
  _Applier(this.document);

  Document document;

  /// In the order to apply: the undo of the last operation is first.
  final inverse = <SliceEdit>[];

  void run(EditAddress address, SliceOp op) {
    final target = _targetFor(address, op);
    final undo = target.apply(op);
    inverse.insertAll(0, undo);
  }

  _Target _targetFor(EditAddress address, SliceOp op) => switch (address) {
    DocumentAddress() => _ConfigTarget(this),
    ScreenAddress(:final screenId) => _ScreenTarget(this, screenId),
    PrefabAddress(:final prefabId, :final child)
        when op is SavePrefab ||
            op is RevertPrefab ||
            op is DeletePrefab ||
            op is RenameChild =>
      _PrefabLevelTarget(this, prefabId, child),
    PrefabAddress(:final prefabId, :final variant, :final child) =>
      variant == null
          ? _prefabTarget(address)
          : _VariantTarget(this, prefabId, variant, child),
    NodeAddress() => _layoutTarget(address),
  };

  Prefab _prefab(String id) =>
      document.prefabs[id] ?? (throw const EditRefused('That prefab is gone.'));

  /// A node of a prefab's tree, or a child of an instance in that tree: the
  /// instance's own overrides, kept in the prefab.
  _Target _prefabTarget(PrefabAddress address) {
    final tree = _PrefabTree(this, address.prefabId);
    final root = _prefab(address.prefabId).root;
    final path = address.child ?? root.id;
    final nodes = {for (final node in root.all) node.id: node};
    if (nodes.containsKey(path)) {
      return _StoredTarget(this, tree, path, address);
    }
    for (
      var cut = path.lastIndexOf('/');
      cut > 0;
      cut = path.lastIndexOf('/', cut - 1)
    ) {
      final owner = nodes[path.substring(0, cut)];
      if (owner != null && owner.isInstance) {
        return _InstanceChildTarget(
          this,
          tree,
          owner.id,
          path.substring(cut + 1),
          address,
        );
      }
    }
    throw const EditRefused(_nothingThere);
  }

  _Target _layoutTarget(NodeAddress address) {
    final nodes = {for (final node in document.layout.all) node.id: node};
    final path = address.path;
    if (nodes.containsKey(path)) {
      return _StoredTarget(this, _LayoutTree(this), path, address);
    }
    for (
      var cut = path.lastIndexOf('/');
      cut > 0;
      cut = path.lastIndexOf('/', cut - 1)
    ) {
      final owner = nodes[path.substring(0, cut)];
      if (owner != null && owner.isInstance) {
        return _InstanceChildTarget(
          this,
          _LayoutTree(this),
          owner.id,
          path.substring(cut + 1),
          address,
        );
      }
    }
    throw const EditRefused(_nothingThere);
  }

  /// The prefabs that are the user's own.
  List<Prefab> get ownPrefabs =>
      Prefab.listFromJson(document.settings[prefabsSetting]);

  /// Sets the user's [prefab], and what every later operation sees of it.
  void setPrefab(Prefab prefab) =>
      setOwnPrefabs(withPrefab(ownPrefabs, prefab));

  /// Sets all the user's prefabs; what every later operation sees is those on
  /// top of the pack's.
  void setOwnPrefabs(List<Prefab> own) {
    document = document.copyWith(
      settings: {
        ...document.settings,
        prefabsSetting: [for (final one in own) one.toJson()],
      },
      prefabs: {
        ...document.shippedPrefabs,
        for (final prefab in own) prefab.id: prefab,
      },
    );
  }

  /// Every node of the tree an operation is in, for ids that must stay free.
  Iterable<Node> nodesIn(_Tree tree) =>
      tree is _PrefabTree ? tree._prefab.root.all : document.layout.all;

  void setLayout(Layout layout) => document = document.copyWith(layout: layout);
}

/// What an address points at, and how each operation changes it.
abstract class _Target {
  /// Does [op]; the edits that undo it.
  List<SliceEdit> apply(SliceOp op);
}

/// [node] with ids that are free among [used], which they are added to: the
/// ids it has where they are free, else suffixed. An instance's holders go by
/// its id.
Node freshened(Node node, Set<String> used) {
  final id = freeId(node.id, used);
  used.add(id);
  if (node.isInstance) {
    return node.copyWith(
      id: id,
      children: [
        for (final holder in node.children) _holderFreshened(holder, id, used),
      ],
    );
  }
  return node.copyWith(
    id: id,
    children: [for (final child in node.children) freshened(child, used)],
  );
}

Node _holderFreshened(Node holder, String instanceId, Set<String> used) {
  final id = switch (holder.slotVariable) {
    final variable? => slotHolderId(instanceId, variable),
    null => holder.id,
  };
  used.add(id);
  return holder.copyWith(
    id: id,
    children: [for (final child in holder.children) freshened(child, used)],
  );
}
