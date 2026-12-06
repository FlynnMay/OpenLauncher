import 'package:openlauncher_domain/edits/clip.dart';
import 'package:openlauncher_domain/edits/edit.dart';
import 'package:openlauncher_domain/edits/edit_address.dart';
import 'package:openlauncher_domain/edits/slice_edit.dart';
import 'package:openlauncher_domain/edits/slice_op.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:openlauncher_domain/tree/screen.dart';

part 'handle.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// The whole file; its handles change it in place and [edit] records it.
class Document {
  Document({
    required this._layout,
    this._settings = const {},
    this._layoutIsTheUsers = true,
    this.startingLayout,
    this._prefabs = const {},
    this.shippedPrefabs = const {},
  });

  Layout get layout => _layout;

  /// Each setting as JSON. Only a key that is here can be set.
  Map<String, Object?> get settings => _settings;

  /// False while [layout] is the pack's starting layout, which is not saved.
  bool get layoutIsTheUsers => _layoutIsTheUsers;

  /// The layout the pack starts with, if the app knows it.
  final Layout? startingLayout;

  /// Every prefab in use by id, the packs' and the user's.
  Map<String, Prefab> get prefabs => _prefabs;

  /// The prefabs packs ship, by id: what a reverted prefab goes back to.
  final Map<String, Prefab> shippedPrefabs;

  /// What was done through the handles since this document was made.
  Edit get edit => Edit(List.unmodifiable(_done));

  /// A new document with these parts changed and nothing recorded.
  Document copyWith({
    Layout? layout,
    Map<String, Object?>? settings,
    bool? layoutIsTheUsers,
    Map<String, Prefab>? prefabs,
  }) => Document(
    layout: layout ?? _layout,
    settings: settings ?? _settings,
    layoutIsTheUsers: layoutIsTheUsers ?? _layoutIsTheUsers,
    startingLayout: startingLayout,
    prefabs: prefabs ?? _prefabs,
    shippedPrefabs: shippedPrefabs,
  );

  /// The node [address] names in template syntax: `card-3/title#text`.
  Handle find(String address) {
    final path = NodePath.parse(address);
    if (path.keyword != null || path.segments.isEmpty) {
      throw EditRefused('"$address" does not name a node to change.');
    }
    return Handle._found(
      this,
      NodeAddress(path.segments.join('/')),
      path.module,
    );
  }

  /// The node [id] on the screens, read as it is, not as an address.
  Handle node(String id) => Handle._found(this, NodeAddress(id));

  ScreenHandle screen(String id) => ScreenHandle._(this, id);

  PrefabHandle prefab(String id) => PrefabHandle._(this, id);

  /// Sets a whole setting.
  void set(String key, Object? value) => _atDocument(SetSetting(key, value));

  /// Sets one entry of a setting that is a map; null takes it away.
  void setEntry(String key, String entry, Object? value) =>
      _atDocument(SetEntry(key, entry, value));

  /// Changes pack node [id] as an instance changes its prefab: [values] at
  /// the top (`name`), or in [module]; a null value puts back the pack's.
  void override(String id, Map<String, Object?> values, [String? module]) {
    final all = overridesFromJson(_settings[overridesKey]);
    setEntry(overridesKey, id, withOverride(all, id, values, module)[id]);
  }

  /// The setting holding the changes to pack nodes.
  static const overridesKey = 'overrides';

  /// An empty screen; the id it got. [id] is wanted, not promised.
  String addScreen({String? id, String label = ''}) {
    final add = AddScreen(id: id, label: label);
    final free = add.idIn(_layout);
    _atDocument(add);
    return free;
  }

  /// [screen] put back as it was, at place [index] among the screens.
  void restoreScreen(Screen screen, int index) =>
      _atDocument(RestoreScreen(screen, index));

  /// The screen the launcher opens on, or the last shown; null keeps it.
  void startup({String? screenId, bool? remember}) =>
      _atDocument(SetStartup(screenId: screenId, remember: remember));

  /// Puts in [layout] as the user's own.
  void replaceLayout(Layout layout) => _atDocument(SetLayout(layout));

  /// Back to the layout the pack starts with.
  void resetLayout() => _atDocument(const ResetLayout());

  /// The apps taken off the screens, which are not put back.
  void setRemoved(Set<String> ids) => _atDocument(SetRemoved(ids));

  /// The container new apps arrive in.
  void setInbox(String containerId) => _atDocument(SetInbox(containerId));

  Layout _layout;
  Map<String, Object?> _settings;
  bool _layoutIsTheUsers;
  Map<String, Prefab> _prefabs;
  final _done = <SliceEdit>[];

  void _atDocument(SliceOp op) => _run(const DocumentAddress(), op);

  void _run(EditAddress address, SliceOp op) {
    final result = SliceEdit(address, [op]).apply(this);
    _take(result.document);
    _record(address, op);
  }

  void _take(Document other) {
    _layout = other._layout;
    _settings = other._settings;
    _layoutIsTheUsers = other._layoutIsTheUsers;
    _prefabs = other._prefabs;
  }

  void _record(EditAddress address, SliceOp op) {
    final last = _done.lastOrNull;
    if (last != null && last.address == address) {
      _done.last = SliceEdit(address, [...last.ops, op]);
      return;
    }
    _done.add(SliceEdit(address, [op]));
  }

  Node _nodeAt(EditAddress address) => switch (address) {
    DocumentAddress() ||
    ScreenAddress() => throw const EditRefused('There is no node there.'),
    PrefabAddress(:final prefabId, :final variant, :final child) => _inPrefab(
      prefabId,
      variant,
      child,
    ),
    NodeAddress(:final path) => _onScreens(path),
  };

  Node _inPrefab(String id, String? variant, String? child) {
    final prefab =
        _prefabs[id] ?? (throw const EditRefused('That prefab is gone.'));
    final shown = variant == null ? prefab.root : prefab.rootAs(variant);
    return _within(shown.all, child ?? prefab.root.id);
  }

  Node _onScreens(String path) => _within(_layout.all, path);

  /// The node [wanted] among [all], or an instance's child as it shows it.
  Node _within(Iterable<Node> all, String wanted) {
    final nodes = {for (final node in all) node.id: node};
    if (nodes[wanted] case final node?) return node;
    for (
      var cut = wanted.lastIndexOf('/');
      cut > 0;
      cut = wanted.lastIndexOf('/', cut - 1)
    ) {
      final owner = nodes[wanted.substring(0, cut)];
      if (owner != null && owner.isInstance) {
        return _childShownBy(owner, '${owner.id}/${wanted.substring(cut + 1)}');
      }
    }
    throw const EditRefused('There is nothing there.');
  }

  Node _childShownBy(Node instance, String id) =>
      resolved(
        instance,
        _prefabs,
      ).all.where((node) => node.id == id).firstOrNull ??
      (throw const EditRefused('There is nothing there.'));
}
