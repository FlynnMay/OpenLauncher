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

  Map<String, Object?> get settings => _settings;

  bool get layoutIsTheUsers => _layoutIsTheUsers;

  final Layout? startingLayout;

  Map<String, Prefab> get prefabs => _prefabs;

  final Map<String, Prefab> shippedPrefabs;

  Edit get edit => Edit(List.unmodifiable(_done));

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

  Handle node(String id) => Handle._found(this, NodeAddress(id));

  ScreenHandle screen(String id) => ScreenHandle._(this, id);

  PrefabHandle prefab(String id) => PrefabHandle._(this, id);

  void set(String key, Object? value) => _atDocument(SetSetting(key, value));

  void setEntry(String key, String entry, Object? value) =>
      _atDocument(SetEntry(key, entry, value));

  void override(String id, Map<String, Object?> values, [String? module]) {
    final all = Overrides.fromJson(_settings[overridesKey]);
    setEntry(overridesKey, id, all.withValues(id, values, module: module)[id]);
  }

  static const overridesKey = 'overrides';

  String addScreen({String? id, String label = ''}) {
    final add = AddScreen(id: id, label: label);
    final free = add.idIn(_layout);
    _atDocument(add);
    return free;
  }

  void restoreScreen(Screen screen, int index) =>
      _atDocument(RestoreScreen(screen, index));

  void startup({String? screenId, bool? remember}) =>
      _atDocument(SetStartup(screenId: screenId, remember: remember));

  void replaceLayout(Layout layout) => _atDocument(SetLayout(layout));

  void resetLayout() => _atDocument(const ResetLayout());

  void setRemoved(Set<String> ids) => _atDocument(SetRemoved(ids));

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
