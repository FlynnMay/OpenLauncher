part of 'document.dart';

class Handle {
  Handle._(this._document, this._address, [this._boundModule]);

  factory Handle._found(
    Document document,
    EditAddress address, [
    String? module,
  ]) {
    document._nodeAt(address);
    return Handle._(document, address, module);
  }

  Node get node => _document._nodeAt(_address);

  Document get document => _document;

  Handle module(String name) => Handle._(_document, _address, name);

  Handle set(String field, Object? value) =>
      _do(SetField(_module, field, value));

  Handle revert(String field) => _do(RevertField(_module, field));

  Handle setModule(ModuleValues? values) => _do(SetModule(_module, values));

  Handle addModule() => _do(AddModule(_module));

  Handle removeModule() => _do(RemoveModule(_module));

  Handle switchModule({required bool on}) => _do(SwitchModule(_module, on));

  ModuleClip copyModule() => ModuleClip(_module, {...?node.modules[_module]});

  Handle pasteModule(Clip clip) {
    if (clip is! ModuleClip) throw const EditRefused('That is not a module.');
    return _do(SetModule(clip.module, clip.values));
  }

  Handle rename(String name) => _do(SetName(name));

  Handle transform(NodeTransform transform) => _do(SetTransform(transform));

  Handle place(Box rect, Extent size) => _do(Place(rect, size));

  Handle showVariant(String? variant) => _do(SetVariant(variant));

  Handle setOverrides(Overrides overrides) => _do(SetOverrides(overrides));

  Handle unpack() => _do(const Unpack());

  void remove() => _do(const RemoveNode());

  Handle replace(Node node) => _do(ReplaceNode(node));

  Handle makePrefab(String prefabId, String prefabName, {Extent? size}) =>
      _do(MakePrefab(prefabId, prefabName, size: size));

  Handle changeId(String to) => _do(RenameChild(to));

  Clip copy() => NodeClip(_stored());

  Clip cut() {
    final clip = NodeClip(_stored(), cut: true);
    remove();
    return clip;
  }

  Handle paste(
    Clip clip, {
    Where where = Where.into,
    double? x,
    double? y,
    Box? rect,
    Extent? size,
  }) => _do(Insert(where, _nodeClip(clip), x: x, y: y, rect: rect, size: size));

  Handle change(Node Function(Node node) how) {
    final before = node;
    _moduleChanges(before, how(before)).forEach(_do);
    return this;
  }

  final Document _document;
  final EditAddress _address;
  final String? _boundModule;

  String get _module =>
      _boundModule ??
      (throw const EditRefused('Name a module to change first.'));

  Handle _do(SliceOp op) {
    _document._run(_address, op);
    return this;
  }

  Node _stored() => switch (_address) {
    NodeAddress(:final path)
        when !_document._layout.all.any((node) => node.id == path) =>
      throw const EditRefused(
        'A child of a prefab belongs to the prefab, so it cannot be moved.',
      ),
    PrefabAddress(variant: != null) => throw const EditRefused(
      'A variant only overrides values; its nodes belong to the prefab.',
    ),
    _ => node,
  };
}

class ScreenHandle {
  ScreenHandle._(this._document, this._id);

  void rename(String label) => _do(RenameScreen(label));

  void remove() => _do(const RemoveScreen());

  String duplicate() {
    final copyId = DuplicateScreen.copyIdIn(_document._layout, _id);
    _do(const DuplicateScreen());
    return copyId;
  }

  final Document _document;
  final String _id;

  void _do(SliceOp op) => _document._run(ScreenAddress(_id), op);
}

class PrefabHandle {
  PrefabHandle._(this._document, this._id, [this._variant]);

  PrefabHandle variant(String? name) => PrefabHandle._(_document, _id, name);

  Handle get root => Handle._found(_document, _at());

  Handle node(String id) => Handle._found(_document, _at(id));

  Handle find(String address) {
    final path = NodePath.parse(address);
    if (path.keyword != null || path.segments.isEmpty) {
      throw EditRefused('"$address" does not name a node to change.');
    }
    return Handle._found(_document, _at(path.segments.join('/')), path.module);
  }

  void save(Prefab prefab) => _do(SavePrefab(prefab));

  void revert() => _do(const RevertPrefab());

  void delete() => _do(const DeletePrefab());

  final Document _document;
  final String _id;
  final String? _variant;

  EditAddress _at([String? child]) => PrefabAddress(
    _id,
    variant: _variant,
    child: child == null || child == _document._prefabs[_id]?.root.id
        ? null
        : child,
  );

  void _do(SliceOp op) => _document._run(PrefabAddress(_id), op);
}

NodeClip _nodeClip(Clip clip) =>
    clip is NodeClip ? clip : throw const EditRefused('That is not a node.');

List<SliceOp> _moduleChanges(Node before, Node after) => [
  for (final module in {...before.modules.keys, ...after.modules.keys})
    if (!jsonEquals(before.modules[module], after.modules[module]))
      SetModule(module, after.modules[module]),
];
