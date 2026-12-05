part of 'document.dart';

// ---------------------------------------------------------------------------
// Public
// ---------------------------------------------------------------------------

/// A node in a [Document]; each call changes it at once or throws.
class Handle {
  Handle._(this._document, this._address, [this._boundModule]);

  /// Refuses an address with nothing there, as soon as it is found.
  factory Handle._found(
    Document document,
    EditAddress address, [
    String? module,
  ]) {
    document._nodeAt(address);
    return Handle._(document, address, module);
  }

  /// The node as its address shows it now.
  Node get node => _document._nodeAt(_address);

  /// The document this handle changes.
  Document get document => _document;

  /// This node, with [name] as the module the module calls change.
  Handle module(String name) => Handle._(_document, _address, name);

  /// Sets [field] of the module; null puts back what it would be without.
  Handle set(String field, Object? value) =>
      _do(SetField(_module, field, value));

  /// Hands [field] back to what the prefab gives, or takes it away.
  Handle revert(String field) => _do(RevertField(_module, field));

  /// Puts [values] as all of the module's values; null takes it off.
  Handle setModule(ModuleValues? values) => _do(SetModule(_module, values));

  /// Adds the module, and the modules it needs.
  Handle addModule() => _do(AddModule(_module));

  Handle removeModule() => _do(RemoveModule(_module));

  /// Switches the module on or off, keeping its values.
  Handle switchModule({required bool on}) => _do(SwitchModule(_module, on));

  /// The module's values as the address shows them; nothing changes.
  ModuleClip copyModule() => ModuleClip(_module, {...?node.modules[_module]});

  /// Puts a copied module's values on this node.
  Handle pasteModule(Clip clip) {
    if (clip is! ModuleClip) throw const EditRefused('That is not a module.');
    return _do(SetModule(clip.module, clip.values));
  }

  /// Names the node; empty takes the name away.
  Handle rename(String name) => _do(SetName(name));

  Handle transform(NodeTransform transform) => _do(SetTransform(transform));

  /// Moves a node of a free container to cover [rect] of it, [size] big.
  Handle place(Box rect, Extent size) => _do(Place(rect, size));

  /// Makes an instance show another variant of its prefab; null the first.
  Handle showVariant(String? variant) => _do(SetVariant(variant));

  /// An instance's own differences from its prefab; none resets it.
  Handle setOverrides(Overrides overrides) => _do(SetOverrides(overrides));

  /// Turns an instance into plain nodes, as its prefab shows it.
  Handle unpack() => _do(const Unpack());

  /// Takes the node, and what it holds, out.
  void remove() => _do(const RemoveNode());

  /// Puts [node] in place of this one.
  Handle replace(Node node) => _do(ReplaceNode(node));

  /// Makes a prefab of the node and its contents, which an instance replaces.
  Handle makePrefab(String prefabId, String prefabName, {Extent? size}) =>
      _do(MakePrefab(prefabId, prefabName, size: size));

  /// Calls a prefab's child [to] instead, and everything that names it.
  Handle changeId(String to) => _do(RenameChild(to));

  /// The node and all it holds, as a value; nothing changes.
  Clip copy() => NodeClip(_stored());

  /// The node and all it holds, taken out of its place.
  Clip cut() {
    final clip = NodeClip(_stored(), cut: true);
    remove();
    return clip;
  }

  /// Puts [clip] [where] this node is; a grid cell or free rect if given.
  Handle paste(
    Clip clip, {
    Where where = Where.into,
    double? x,
    double? y,
    Box? rect,
    Extent? size,
  }) => _do(Insert(where, _nodeClip(clip), x: x, y: y, rect: rect, size: size));

  /// Changes the node by [how], kept as the modules that came out different.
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

  /// The node as stored; an instance's child is only overrides, so refused.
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

/// A screen of a [Document] as a whole.
class ScreenHandle {
  ScreenHandle._(this._document, this._id);

  void rename(String label) => _do(RenameScreen(label));

  /// Takes the screen away; the last one stays.
  void remove() => _do(const RemoveScreen());

  /// A copy of the screen next to it, with new nodes; the copy's id.
  String duplicate() {
    final copyId = DuplicateScreen.copyIdIn(_document._layout, _id);
    _do(const DuplicateScreen());
    return copyId;
  }

  final Document _document;
  final String _id;

  void _do(SliceOp op) => _document._run(ScreenAddress(_id), op);
}

/// A prefab of a [Document], or one of its variants.
class PrefabHandle {
  PrefabHandle._(this._document, this._id, [this._variant]);

  /// The same prefab as [name] overrides it; null the prefab itself.
  PrefabHandle variant(String? name) => PrefabHandle._(_document, _id, name);

  Handle get root => Handle._found(_document, _at());

  /// The child [id] of the prefab, with no address syntax read.
  Handle node(String id) => Handle._found(_document, _at(id));

  /// The child [address] names, written as a template names it.
  Handle find(String address) {
    final path = NodePath.parse(address);
    if (path.keyword != null || path.segments.isEmpty) {
      throw EditRefused('"$address" does not name a node to change.');
    }
    return Handle._found(_document, _at(path.segments.join('/')), path.module);
  }

  /// Saves [prefab] whole as the user's, new or not.
  void save(Prefab prefab) => _do(SavePrefab(prefab));

  /// Takes away the user's own copy, so the pack's shows.
  void revert() => _do(const RevertPrefab());

  /// Deletes the user's prefab, and unpacks its instances where they stand.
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

// ---------------------------------------------------------------------------
// Private
// ---------------------------------------------------------------------------

NodeClip _nodeClip(Clip clip) =>
    clip is NodeClip ? clip : throw const EditRefused('That is not a node.');

/// Each module that differs between [before] and [after], set whole.
List<SliceOp> _moduleChanges(Node before, Node after) => [
  for (final module in {...before.modules.keys, ...after.modules.keys})
    if (!jsonEquals(before.modules[module], after.modules[module]))
      SetModule(module, after.modules[module]),
];
