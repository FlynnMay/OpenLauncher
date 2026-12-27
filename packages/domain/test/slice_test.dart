import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:openlauncher_domain/tree/screen.dart';
import 'package:openlauncher_domain/tree/tree_repair.dart';
import 'package:test/test.dart';

Prefab cardPrefab() => Prefab(
  id: 'card',
  name: 'Card',
  root: Node.layout(
    id: 'root',
    children: [
      const Node(
        id: 'image',
        modules: {
          'picture': {'fit': 'cover'},
        },
      ),
      const Node(
        id: 'name',
        modules: {
          'text': {'size': 18},
        },
      ),
    ],
  ),
  variants: const {
    'row': PrefabVariant(
      'Row',
      Overrides({
        'name': {
          'modules': {
            'text': {'size': 14},
          },
        },
      }),
    ),
  },
);

Node card(String id, [Overrides overrides = const Overrides()]) => Node.of(
  'app:$id',
  id: id,
  prefab: 'card',
  variable: 'what',
).copyWith(overrides: overrides);

Document document() {
  final prefab = cardPrefab();
  return Document(
    layout: Layout(
      inbox: 'main',
      startup: const Startup('home'),
      screens: [
        Screen(
          id: 'home',
          root: Node.layout(
            id: 'main',
            children: [
              card('a'),
              card(
                'b',
                Overrides({
                  'image': {
                    'modules': {
                      'picture': {'fit': 'contain'},
                    },
                  },
                }),
              ),
              Node.layout(id: 'shelf', children: [card('c')]),
            ],
          ),
        ),
      ],
    ),
    settings: {
      'prefabs': [prefab.toJson()],
    },
    prefabs: {prefab.id: prefab},
  );
}

Object? fitOf(Node node) => node.modules['picture']?['fit'];

List<String> ids(Document doc, String container) => [
  for (final child in doc.layout.node(container)!.children) child.id,
];

extension on Edit {
  SliceResult applied(Document before) =>
      (document: applyTo(before), inverse: undoing(before).sliceEdits);
}

Document undone(Document after, List<SliceEdit> inverse) {
  var doc = after;
  for (final edit in inverse) {
    doc = edit.apply(doc).document;
  }
  return doc;
}

void main() {
  unpackedTests();
  nestedTests();
  stepFourTests();
  stepThreeTests();
  stepTwoTests();
  group('EditAddress', () {
    test('is written as JSON and read back', () {
      for (final address in const [
        DocumentAddress(),
        PrefabAddress('card'),
        PrefabAddress('card', child: 'image'),
        PrefabAddress('card', variant: 'row', child: 'name'),
        PrefabAddress('system:card', child: 'image'),
        NodeAddress('a'),
        NodeAddress('a/image'),
        ScreenAddress('home'),
      ]) {
        expect(EditAddress.fromJson(address.toJson()), address);
      }
    });

    test('refuses what is not one', () {
      expect(
        () => EditAddress.fromJson('layout:a'),
        throwsA(isA<EditRefused>()),
      );
      expect(() => EditAddress.fromJson({}), throwsA(isA<EditRefused>()));
    });
  });

  group('editing fields', () {
    test('a prefab child is changed for the prefab, and undone', () {
      final before = document();
      final slice = before.copyWith().prefab('card').node('image')
        ..module('picture').set('fit', 'contain');
      expect(fitOf(slice.node), 'contain');
      final saved = slice.document.edit;
      final result = saved.applied(before);
      final prefab = result.document.prefabs['card']!;
      expect(
        fitOf(prefab.root.all.firstWhere((n) => n.id == 'image')),
        'contain',
      );
      expect(result.document.layout.toJson(), before.layout.toJson());
      final back = undone(result.document, result.inverse);
      expect(
        fitOf(
          back.prefabs['card']!.root.all.firstWhere((n) => n.id == 'image'),
        ),
        'cover',
      );
    });

    test(
      'a variant keeps its own overrides, and one equal to the base clears',
      () {
        final before = document();
        final set =
            (before.copyWith().prefab('card').variant('row').node('name')
                  ..module('text').set('size', 20))
                .document
                .edit
                .applied(before)
                .document;
        expect(set.prefabs['card']!.variants['row']!.overrides['name'], {
          'modules': {
            'text': {'size': 20},
          },
        });
        final cleared =
            (set.copyWith().prefab('card').variant('row').node('name')
                  ..module('text').set('size', 18))
                .document
                .edit
                .applied(set)
                .document;
        expect(cleared.prefabs['card']!.variants['row']!.overrides, isEmpty);
        expect(
          cleared.prefabs['card']!.root.all
              .firstWhere((n) => n.id == 'name')
              .modules['text'],
          {'size': 18},
        );
      },
    );

    test('an instance child changes only that instance', () {
      final before = document();
      final result = (before.copyWith().node(
        'a/image',
      )..module('picture').set('fit', 'contain')).document.edit.applied(before);
      final layout = result.document.layout;
      expect(layout.node('a')!.overrides['image'], isNotEmpty);
      expect(layout.node('b')!.overrides, before.layout.node('b')!.overrides);
      expect(
        result.document.prefabs['card']!.toJson(),
        before.prefabs['card']!.toJson(),
      );
      final back = undone(result.document, result.inverse);
      expect(back.layout.node('a')!.overrides, isEmpty);
    });

    test('reverting an instance child hands it back to the prefab', () {
      final before = document();
      final reverted =
          (before.copyWith().node('b/image')..module('picture').revert('fit'))
              .document
              .edit
              .applied(before)
              .document;
      expect(reverted.layout.node('b')!.overrides, isEmpty);
    });

    test('the view of an instance child is as the instance draws it', () {
      expect(fitOf(document().copyWith().node('b/image').node), 'contain');
      expect(fitOf(document().copyWith().node('a/image').node), 'cover');
    });

    test('a missing address or child is refused', () {
      expect(
        () => document().copyWith().node('zzz'),
        throwsA(isA<EditRefused>()),
      );
      expect(
        () => document().copyWith().prefab('card').node('zzz'),
        throwsA(isA<EditRefused>()),
      );
      expect(
        () => document().copyWith().prefab('none').root,
        throwsA(isA<EditRefused>()),
      );
    });
  });

  group('cut, copy and paste', () {
    test(
      'a cut keeps its ids and goes where it is pasted, undone in two steps',
      () {
        final before = document();
        final cut = before.copyWith().node('b');
        final clip = cut.cut();
        expect((clip as NodeClip).cut, isTrue);
        final removed = cut.document.edit.applied(before);
        expect(ids(removed.document, 'main'), ['a', 'shelf']);

        final paste = removed.document.copyWith().node('c')
          ..paste(clip, where: Where.after);
        final pasted = paste.document.edit.applied(removed.document);
        expect(ids(pasted.document, 'shelf'), ['c', 'b']);

        final one = undone(pasted.document, pasted.inverse);
        expect(ids(one, 'shelf'), ['c']);
        final two = undone(one, removed.inverse);
        expect(two.layout.toJson(), before.layout.toJson());
      },
    );

    test('a copy of something with no entity gets a new id', () {
      final before = document();
      final plain = Document(
        layout: before.layout.withContainer(
          'main',
          (main) => main.copyWith(
            children: [
              ...main.children,
              Node.layout(id: 'spacer'),
            ],
          ),
        ),
        settings: before.settings,
        prefabs: before.prefabs,
      );
      final clip = plain.copyWith().node('spacer').copy();
      final result = (plain.copyWith().node(
        'spacer',
      )..paste(clip, where: Where.after)).document.edit.applied(plain);
      expect(ids(result.document, 'main').last, 'spacer-2');
      expect(
        undone(result.document, result.inverse).layout.toJson(),
        plain.layout.toJson(),
      );
    });

    test('a copy of a card that holds an entity places it a second time', () {
      final before = document();
      final clip = before.copyWith().node('a').copy();
      final result = (before.copyWith().node(
        'b',
      )..paste(clip, where: Where.after)).document.edit.applied(before);
      expect(ids(result.document, 'main'), ['a', 'b', 'a-2', 'shelf']);
      expect(result.document.layout.node('a-2')!.handed, ['app:a']);
      expect(
        undone(result.document, result.inverse).layout.toJson(),
        before.layout.toJson(),
      );
    });

    test('pasting into a place that cannot hold it is refused', () {
      final before = document();
      final clip = before.copyWith().node('a').cut();
      expect(
        () => before.copyWith().node('b').paste(clip),
        throwsA(isA<EditRefused>()),
      );
    });

    test('a module is copied from one node and pasted on another', () {
      final before = document();
      final clip = before
          .copyWith()
          .prefab('card')
          .node('image')
          .module('picture')
          .copyModule();
      final result =
          (before.copyWith().prefab('card').node('name')..pasteModule(clip))
              .document
              .edit
              .applied(before);
      final name = result.document.prefabs['card']!.root.all.firstWhere(
        (n) => n.id == 'name',
      );
      expect(name.modules['picture'], {'fit': 'cover'});
      final back = undone(result.document, result.inverse);
      expect(
        back.prefabs['card']!.root.all
            .firstWhere((n) => n.id == 'name')
            .modules['picture'],
        isNull,
      );
    });

    test(
      'a child of a prefab, shown through an instance, cannot be lifted out',
      () {
        expect(
          () => document().copyWith().node('a/image').cut(),
          throwsA(isA<EditRefused>()),
        );
      },
    );

    test('a prefab cannot take a copy of itself', () {
      final before = document();
      final clip = NodeClip(card('x'));
      expect(
        () =>
            (before.copyWith().prefab('card').node('image')
                  ..paste(clip, where: Where.after))
                .document
                .edit
                .applied(before),
        throwsA(isA<EditRefused>()),
      );
    });

    test('cutting and pasting inside a prefab works', () {
      final before = document();
      final slice = before.copyWith().prefab('card').node('image');
      final clip = slice.cut();
      final removed = slice.document.edit.applied(before);
      final pasted =
          (removed.document.copyWith().prefab('card').node('name')
                ..paste(clip, where: Where.after))
              .document
              .edit
              .applied(removed.document)
              .document;
      expect(
        [for (final c in pasted.prefabs['card']!.root.children) c.id],
        ['name', 'image'],
      );
    });
  });

  group('as data', () {
    test('an edit survives JSON and does the same', () {
      final before = document();
      final clip = before.copyWith().node('b').cut();
      final slice = before.copyWith().node('c')
        ..module('picture').set('fit', 'contain')
        ..paste(clip, where: Where.after);
      final edit = slice.document.edit;
      final read = Edit.fromJson(edit.toJson());
      expect(read.toJson(), edit.toJson());
      expect(
        read.applyTo(before).layout.toJson(),
        edit.applyTo(before).layout.toJson(),
      );
    });

    test('an operation that is not one is refused', () {
      expect(
        () => SliceOp.fromJson({'op': 'explode'}),
        throwsA(isA<EditRefused>()),
      );
    });
  });
}

void stepTwoTests() {
  group('sizing', () {
    test('a width is kept inside the container and touches only that node', () {
      final before = document();
      final result = (before.copyWith().node(
        'a',
      )..module('sizing').set('w', 99)).document.edit.applied(before);
      expect(result.document.layout.node('a')!.w, lessThanOrEqualTo(5));
      expect(
        result.document.layout.node('b')!.toJson(),
        before.layout.node('b')!.toJson(),
      );
      expect(
        undone(result.document, result.inverse).layout.toJson(),
        before.layout.toJson(),
      );
    });

    test('a screen root has no size to set', () {
      expect(
        () => document().copyWith().node('main').module('sizing').set('w', 2),
        throwsA(isA<EditRefused>()),
      );
    });
  });

  group('whole module values', () {
    test('a module is set to new values and taken off', () {
      final before = document();
      final set =
          (before.copyWith().prefab('card').node('name')
                ..module('text').setModule({'size': 30, 'weight': 700}))
              .document
              .edit
              .applied(before)
              .document;
      expect(set.copyWith().prefab('card').node('name').node.modules['text'], {
        'size': 30,
        'weight': 700,
      });
      final off =
          (set.copyWith().prefab('card').node('name')
                ..module('text').setModule(null))
              .document
              .edit
              .applied(set)
              .document;
      expect(
        off.copyWith().prefab('card').node('name').node.modules['text'],
        isNull,
      );
    });

    test(
      'a change to a node is kept as the modules that came out different',
      () {
        final before = document();
        final slice = before.copyWith().prefab('card').node('image')
          ..change(
            (node) => node
                .withValue('picture', 'fit', 'contain')
                .withValue('text', 'size', 9),
          );
        expect(slice.document.edit.sliceEdits.single.ops, hasLength(2));
        final done = slice.document.edit.applied(before).document;
        final image = done.copyWith().prefab('card').node('image').node;
        expect(image.modules['picture']!['fit'], 'contain');
        expect(image.modules['text']!['size'], 9);
      },
    );
  });

  group('instances', () {
    test('an instance is unpacked into plain nodes, and undone', () {
      final before = document();
      final result = (before.copyWith().node(
        'a',
      )..unpack()).document.edit.applied(before);
      expect(result.document.layout.node('a')!.isInstance, isFalse);
      final back = undone(result.document, result.inverse);
      expect(back.layout.node('a')!.isInstance, isTrue);
    });

    test('something that is not an instance cannot be unpacked', () {
      expect(
        () => document().copyWith().node('shelf').unpack(),
        throwsA(isA<EditRefused>()),
      );
    });
  });

  group('Edit', () {
    test('is read back from its JSON and undone as one step', () {
      final before = document();
      final doc = before.copyWith();
      doc.node('a/image').module('picture').set('fit', 'contain');
      doc.node('b/image').module('picture').revert('fit');
      final read = Edit.fromJson(doc.edit.toJson());
      final after = read.applyTo(before);
      expect(after.layout.node('a')!.overrides, isNotEmpty);
      expect(after.layout.node('b')!.overrides, isEmpty);
      final back = read.undoing(before).applyTo(after);
      expect(back.layout.toJson(), before.layout.toJson());
    });
  });
}

void stepThreeTests() {
  Document withShipped() {
    final base = document();
    return Document(
      layout: base.layout,
      settings: {'prefabs': const []},
      prefabs: base.prefabs,
      shippedPrefabs: base.prefabs,
    );
  }

  group('moving and docking', () {
    test('a move is a cut and an insert in one edit, undone as one', () {
      final before = document();
      final clip = NodeClip(before.layout.node('b')!, cut: true);
      final edit = Edit([
        const SliceEdit(NodeAddress('b'), [RemoveNode()]),
        SliceEdit(NodeAddress('c'), [Insert(Where.after, clip)]),
      ]);
      final after = edit.applyTo(before);
      expect(ids(after, 'main'), ['a', 'shelf']);
      expect(ids(after, 'shelf'), ['c', 'b']);
      expect(
        edit.undoing(before).applyTo(after).layout.toJson(),
        before.layout.toJson(),
      );
    });

    test('a node dropped on a grid takes the cell it is given', () {
      final before = document();
      final grid = Document(
        layout: before.layout.withContainer(
          'shelf',
          (shelf) => shelf.copyWith(children: const []).withModule('layout', {
            'mode': 'grid',
            'columns': 4,
          }),
        ),
        settings: before.settings,
        prefabs: before.prefabs,
      );
      final clip = NodeClip(card('n'));
      final result = SliceEdit(const NodeAddress('shelf'), [
        Insert(Where.into, clip, x: 2, y: 1),
      ]).apply(grid);
      final placed = result.document.layout.node('n')!;
      expect((placed.x, placed.y), (2, 1));
    });

    test('a docked container is put in as it is, taking no cell', () {
      final before = document();
      final docked = Node.layout(id: 'drawer')
          .withModule('overlay', {'dock': 'left'});
      final result = SliceEdit(const NodeAddress('main'), [
        Insert(Where.into, NodeClip(docked)),
      ]).apply(before);
      final drawer = result.document.layout.node('drawer')!;
      expect(drawer.modules['sizing'], isNull);
      expect(
        SliceEdit(const NodeAddress('drawer'), const [
          RemoveNode(),
        ]).apply(result.document).document.layout.node('drawer'),
        isNull,
      );
    });
  });

  group('the prefab library', () {
    test('a new prefab is saved and a revert takes it away again', () {
      final before = withShipped();
      final prefab = Prefab(
        id: 'fresh',
        name: 'Fresh',
        root: Node.layout(id: 'root'),
      );
      final result = SliceEdit(PrefabAddress('fresh'), [
        SavePrefab(prefab),
      ]).apply(before);
      expect(result.document.prefabs.containsKey('fresh'), isTrue);
      expect(result.document.settings['prefabs'], hasLength(1));
      final back = undone(result.document, result.inverse);
      expect(back.prefabs.containsKey('fresh'), isFalse);
      expect(back.settings['prefabs'], isEmpty);
    });

    test('the user\'s copy of a pack prefab goes back to the pack\'s', () {
      final before = withShipped();
      final edited = cardPrefab().copyWith(name: 'Mine');
      final saved = SliceEdit(PrefabAddress('card'), [
        SavePrefab(edited),
      ]).apply(before).document;
      expect(saved.prefabs['card']!.name, 'Mine');
      final reverted = const SliceEdit(PrefabAddress('card'), [
        RevertPrefab(),
      ]).apply(saved);
      expect(reverted.document.prefabs['card']!.name, 'Card');
      expect(reverted.document.settings['prefabs'], isEmpty);
      expect(
        undone(reverted.document, reverted.inverse).prefabs['card']!.name,
        'Mine',
      );
    });

    test(
      'deleting a prefab unpacks its instances, and undo brings them back',
      () {
        final before = document();
        final result = const SliceEdit(PrefabAddress('card'), [
          DeletePrefab(),
        ]).apply(before);
        expect(result.document.layout.node('a')?.isInstance ?? false, isFalse);
        expect(result.document.prefabs.containsKey('card'), isFalse);
        final back = undone(result.document, result.inverse);
        expect(back.layout.node('a')!.isInstance, isTrue);
        expect(back.prefabs.containsKey('card'), isTrue);
      },
    );

    test('a pack\'s prefab is reverted, not deleted', () {
      expect(
        () => const SliceEdit(PrefabAddress('card'), [
          DeletePrefab(),
        ]).apply(withShipped()),
        throwsA(isA<EditRefused>()),
      );
    });

    test('a child is renamed and what names it follows', () {
      final before = document();
      final result = const SliceEdit(PrefabAddress('card', child: 'image'), [
        RenameChild('picture'),
      ]).apply(before);
      final prefab = result.document.prefabs['card']!;
      expect(prefab.root.all.map((n) => n.id), contains('picture'));
      expect(prefab.root.all.map((n) => n.id), isNot(contains('image')));
      expect(result.document.layout.node('b')!.overrides.keys, ['picture']);
      final back = undone(result.document, result.inverse);
      expect(back.layout.node('b')!.overrides.keys, ['image']);
    });

    test('another part of the prefab with that name refuses a rename', () {
      expect(
        () => const SliceEdit(PrefabAddress('card', child: 'image'), [
          RenameChild('name'),
        ]).apply(document()),
        throwsA(isA<EditRefused>()),
      );
    });

    test('a container is made a prefab, and the undo puts it back', () {
      final before = document();
      final result = const SliceEdit(NodeAddress('shelf'), [
        MakePrefab('made', 'Made'),
      ]).apply(before);
      expect(result.document.layout.node('shelf')!.prefab, 'made');
      expect(result.document.prefabs.containsKey('made'), isTrue);
      final back = undone(result.document, result.inverse);
      expect(back.layout.toJson(), before.layout.toJson());
      expect(back.prefabs.containsKey('made'), isFalse);
    });

    test(
      'the inbox made a prefab moves to a container, and an id is not reused',
      () {
        final before = document();
        final inShelf = Document(
          layout: before.layout.copyWith(inbox: 'shelf'),
          settings: before.settings,
          prefabs: before.prefabs,
        );
        final moved = const SliceEdit(NodeAddress('shelf'), [
          MakePrefab('made', 'Made'),
        ]).apply(inShelf);
        expect(moved.document.layout.inbox, isNot('shelf'));
        expect(
          moved.document.layout.node(moved.document.layout.inbox),
          isNotNull,
        );
        expect(undone(moved.document, moved.inverse).layout.inbox, 'shelf');
        expect(
          () => const SliceEdit(NodeAddress('main'), [
            MakePrefab('made', 'Made'),
          ]).apply(before),
          throwsA(isA<EditRefused>()),
        );
        expect(
          () => const SliceEdit(NodeAddress('shelf'), [
            MakePrefab('card', 'Card'),
          ]).apply(before),
          throwsA(isA<EditRefused>()),
        );
      },
    );
  });

  group('the layout as a whole', () {
    test('the removed apps and the inbox are set and undone', () {
      final before = document();
      final result = const SliceEdit(DocumentAddress(), [
        SetRemoved({'app:z'}),
        SetInbox('shelf'),
      ]).apply(before);
      expect(result.document.layout.removed, {'app:z'});
      expect(result.document.layout.inbox, 'shelf');
      final back = undone(result.document, result.inverse);
      expect(back.layout.removed, before.layout.removed);
      expect(back.layout.inbox, before.layout.inbox);
    });
  });
}

void stepFourTests() {
  Document withSettings() => Document(
    layout: document().layout,
    settings: {
      'overrides': {
        'a': {'name': 'Alpha'},
      },
      'wallpaperEvery': 0,
    },
    startingLayout: Layout.blank(),
  );

  group('settings', () {
    test('a whole value is set and the old one comes back', () {
      final before = withSettings();
      final result = const SliceEdit(DocumentAddress(), [
        SetSetting('wallpaperEvery', 5),
      ]).apply(before);
      expect(result.document.settings['wallpaperEvery'], 5);
      expect(
        undone(result.document, result.inverse).settings['wallpaperEvery'],
        0,
      );
    });

    test('one entry of a map is set, and taken away again by its undo', () {
      final before = withSettings();
      final result = const SliceEdit(DocumentAddress(), [
        SetEntry('overrides', 'b', {'name': 'Beta'}),
        SetEntry('overrides', 'a', null),
      ]).apply(before);
      expect(result.document.settings['overrides'], {
        'b': {'name': 'Beta'},
      });
      expect(undone(result.document, result.inverse).settings['overrides'], {
        'a': {'name': 'Alpha'},
      });
    });

    test('something that is not a setting is refused', () {
      expect(
        () => const SliceEdit(DocumentAddress(), [
          SetSetting('layout', 1),
        ]).apply(withSettings()),
        throwsA(isA<EditRefused>()),
      );
      expect(
        () => const SliceEdit(DocumentAddress(), [
          SetEntry('wallpaperEvery', 'x', 1),
        ]).apply(withSettings()),
        throwsA(isA<EditRefused>()),
      );
    });
  });

  group('the layout as the user\'s own', () {
    test('a reset goes to the starting layout, and its undo brings the user\'s back', () {
      final before = withSettings();
      final reset = const SliceEdit(DocumentAddress(), [
        ResetLayout(),
      ]).apply(before);
      expect(reset.document.layoutIsTheUsers, isFalse);
      final back = undone(reset.document, reset.inverse);
      expect(back.layoutIsTheUsers, isTrue);
      expect(back.layout.toJson(), before.layout.toJson());
    });

    test('a reset with no starting layout is refused', () {
      expect(
        () => const SliceEdit(DocumentAddress(), [
          ResetLayout(),
        ]).apply(Document(layout: document().layout)),
        throwsA(isA<EditRefused>()),
      );
    });
  });
}

void nestedTests() {
  Document shelfDocument() {
    final shelf = Prefab(
      id: 'shelf',
      name: 'Shelf',
      root: Node.layout(
        id: 'shelf-root',
        children: [Node(id: 'item', prefab: 'card')],
      ),
    );
    final base = document();
    return Document(
      layout: Layout(
        inbox: 'main',
        startup: const Startup('home'),
        screens: [
          Screen(
            id: 'home',
            root: Node.layout(
              id: 'main',
              children: [Node(id: 's1', prefab: 'shelf')],
            ),
          ),
        ],
      ),
      settings: {
        'prefabs': [cardPrefab().toJson(), shelf.toJson()],
      },
      prefabs: {...base.prefabs, 'shelf': shelf},
    );
  }

  group('an instance inside a prefab', () {
    test('its child is changed in the prefab that holds it, and undone', () {
      final before = shelfDocument();
      final result = const SliceEdit(
        PrefabAddress('shelf', child: 'item/image'),
        [SetField('picture', 'fit', 'contain')],
      ).apply(before);
      final shelf = result.document.prefabs['shelf']!;
      expect(shelf.root.children.single.overrides['image'], isNotEmpty);
      expect(
        result.document.prefabs['card']!.toJson(),
        before.prefabs['card']!.toJson(),
      );
      expect(
        fitOf(
          result.document.copyWith().prefab('shelf').node('item/image').node,
        ),
        'contain',
      );
      expect(
        undone(
          result.document,
          result.inverse,
        ).prefabs['shelf']!.root.children.single.overrides,
        isEmpty,
      );
    });

    test('a shelf on a screen cannot override the card inside it', () {
      expect(
        () => const SliceEdit(NodeAddress('s1/item/image'), [
          SetField('picture', 'fit', 'contain'),
        ]).apply(shelfDocument()),
        throwsA(isA<EditRefused>()),
      );
    });
  });
}

void unpackedTests() {
  Layout placing(Layout layout) => layout.withNodes(
    ['app:a', 'app:b', 'app:c'],
    instance: (entity, id) =>
        Node.of(entity, id: id, prefab: 'card', variable: 'what'),
  );

  int holding(Layout layout, String entity) =>
      layout.all.where((item) => item.handed.contains(entity)).length;

  test('an unpacked card still places its app, so no card is added', () {
    final before = document();
    final unpacked = (before.copyWith().node(
      'a',
    )..unpack()).document.edit.applied(before).document.layout;
    expect(unpacked.node('a')!.isInstance, isFalse);
    final repaired = placing(unpacked);
    expect(holding(repaired, 'app:a'), 1);
    expect(repaired.node('a-2'), isNull);
    expect(repaired.toJson(), unpacked.toJson());
  });

  test('taking away what an unpacked card became unplaces the app', () {
    final before = document();
    final unpacked = (before.copyWith().node(
      'a',
    )..unpack()).document.edit.applied(before).document;
    final removed = const SliceEdit(NodeAddress('a'), [
      RemoveNode(),
    ]).apply(unpacked).document.layout;
    expect(removed.removed, contains('app:a'));
    expect(holding(placing(removed), 'app:a'), 0);
  });
}
