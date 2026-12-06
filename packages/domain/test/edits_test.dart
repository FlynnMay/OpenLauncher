import 'package:openlauncher_domain/edits/edits.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';
import 'package:openlauncher_domain/save/screens.dart';
import 'package:test/test.dart';

List<String> _ids(Layout layout) => [for (final s in layout.screens) s.id];

/// An edit that removes or adds the screen [id], to have something to keep.
Edit _remove(String id) => Edit([
  SliceEdit(ScreenAddress(id), const [RemoveScreen()]),
]);

Edit _add(String id) => Edit([
  SliceEdit(const DocumentAddress(), [AddScreen(id: id)]),
]);

void main() {
  historyKeptAsJson();

  group('Edit as JSON', () {
    test('reads what toJson writes', () {
      final edit = Edit([
        SliceEdit(const DocumentAddress(), [
          const AddScreen(id: 'x', label: 'X'),
          const SetSetting('wallpaperEvery', 5),
          const SetEntry('overrides', 'a', {'name': 'Alpha'}),
          const SetStartup(screenId: 'x', remember: true),
          const ResetLayout(),
        ]),
        const SliceEdit(ScreenAddress('x'), [
          RenameScreen('Y'),
          DuplicateScreen(),
          RemoveScreen(),
        ]),
      ]);
      expect(Edit.fromJson(edit.toJson()).toJson(), edit.toJson());
    });

    test('refuses what is not an edit', () {
      expect(
        () => Edit.fromJson({'type': 'nope'}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => Edit.fromJson({
          'edits': [
            {'address': 'layout:a', 'ops': []},
          ],
        }),
        throwsA(isA<EditRefused>()),
      );
    });
  });

  group('History', () {
    test('undo and redo go back and forth, per session', () {
      final history = History();
      final undo = _remove('a');
      history.recordChange('one', undo);
      expect(history.nextUndo('two'), isNull);
      expect(history.nextUndo('one'), same(undo));

      final redo = _add('a');
      history.recordUndo('one', redo);
      expect(history.nextUndo('one'), isNull);
      expect(history.nextRedo('one'), same(redo));

      history.recordRedo('one', undo);
      expect(history.nextUndo('one'), same(undo));
      expect(history.nextRedo('one'), isNull);
    });

    test('a new change clears what could be redone', () {
      final history = History()
        ..recordChange('one', _remove('a'))
        ..recordUndo('one', _add('a'))
        ..recordChange('one', _remove('b'));
      expect(history.nextRedo('one'), isNull);
    });

    test('keeps only the last [limit] steps', () {
      final history = History(limit: 2)
        ..recordChange('one', _remove('a'))
        ..recordChange('one', _remove('b'))
        ..recordChange('one', _remove('c'));
      history.recordUndo('one', _add('a'));
      history.recordUndo('one', _add('b'));
      expect(history.nextUndo('one'), isNull);
    });
  });

  group('what an edit changes', () {
    Set<String> areas(EditAddress address, List<SliceOp> ops) =>
        Edit([SliceEdit(address, ops)]).areas;

    const set = SetField('text', 'size', 3);

    test(
      'edits to different nodes do not overlap, a node and its child do',
      () {
        expect(
          areasOverlap(
            areas(const NodeAddress('a'), [set]),
            areas(const NodeAddress('b'), [set]),
          ),
          isFalse,
        );
        expect(
          areasOverlap(
            areas(const NodeAddress('a'), [set]),
            areas(const NodeAddress('a'), [set]),
          ),
          isTrue,
        );
        expect(
          areasOverlap(
            areas(const NodeAddress('a'), [set]),
            areas(const NodeAddress('a/image'), [set]),
          ),
          isTrue,
        );
        expect(
          areasOverlap(
            areas(const NodeAddress('a/image'), [set]),
            areas(const NodeAddress('a/name'), [set]),
          ),
          isFalse,
        );
      },
    );

    test('children of one prefab are apart, the prefab as a whole is not', () {
      expect(
        areasOverlap(
          areas(const PrefabAddress('p', child: 'x'), [set]),
          areas(const PrefabAddress('p', child: 'y'), [set]),
        ),
        isFalse,
      );
      expect(
        areasOverlap(
          areas(const PrefabAddress('p', child: 'x'), [set]),
          areas(const PrefabAddress('p'), const [DeletePrefab()]),
        ),
        isTrue,
      );
    });

    test(
      'settings are apart from nodes, and entries of one map from each other',
      () {
        final name = areas(const DocumentAddress(), const [
          SetEntry('overrides', 'a', {'name': 'A'}),
        ]);
        expect(
          areasOverlap(
            name,
            areas(const DocumentAddress(), const [
              SetEntry('overrides', 'b', {'name': 'B'}),
            ]),
          ),
          isFalse,
        );
        expect(
          areasOverlap(
            name,
            areas(const DocumentAddress(), const [
              SetEntry('overrides', 'a', {'name': 'Z'}),
            ]),
          ),
          isTrue,
        );
        expect(
          areasOverlap(
            name,
            areas(const DocumentAddress(), const [SetSetting('overrides', {})]),
          ),
          isTrue,
        );
        expect(
          areasOverlap(name, areas(const NodeAddress('a'), [set])),
          isFalse,
        );
      },
    );

    test('the tree as a whole overlaps every node and screen', () {
      final whole = areas(const DocumentAddress(), const [AddScreen(id: 'x')]);
      expect(areasOverlap(whole, areas(const NodeAddress('a'), [set])), isTrue);
      expect(
        areasOverlap(
          whole,
          areas(const ScreenAddress('home'), const [RenameScreen('H')]),
        ),
        isTrue,
      );
      expect(
        areasOverlap(
          whole,
          areas(const DocumentAddress(), const [SetSetting('toasts', {})]),
        ),
        isFalse,
      );
    });

    test('everywhere overlaps everything', () {
      expect(
        areasOverlap(const {everywhere}, areas(const NodeAddress('a'), [set])),
        isTrue,
      );
    });
  });

  group('screens', () {
    final blank = Document(layout: Layout.blank());

    Document run(Document document, List<SliceEdit> edits) =>
        Edit(edits).applyTo(document);

    test('an added screen has a free id, and is removed again by its undo', () {
      final edit = Edit([
        SliceEdit(const DocumentAddress(), [const AddScreen(label: 'Kitchen')]),
      ]);
      final once = edit.applyTo(blank);
      final twice = edit.applyTo(once);
      expect(_ids(twice.layout), ['home', 'kitchen', 'kitchen-2']);
      expect(once.layout.screen('kitchen')!.root.name, 'Kitchen');
      // The undo takes away the screen it made, not one with the same id.
      final back = edit.undoing(once).applyTo(twice);
      expect(_ids(back.layout), ['home', 'kitchen']);
    });

    test('the last screen stays, and one that is not there is refused', () {
      expect(() => _remove('home').applyTo(blank), throwsA(isA<EditRefused>()));
      final two = run(blank, [
        const SliceEdit(DocumentAddress(), [AddScreen(id: 'tv')]),
      ]);
      expect(() => _remove('nope').applyTo(two), throwsA(isA<EditRefused>()));
      expect(_ids(_remove('tv').applyTo(two).layout), ['home']);
    });

    test('a removed screen comes back as it was, where it was', () {
      final three = run(blank, [
        const SliceEdit(DocumentAddress(), [AddScreen(id: 'b')]),
        const SliceEdit(DocumentAddress(), [AddScreen(id: 'c')]),
      ]);
      final edit = _remove('b');
      final restored = edit.undoing(three).applyTo(edit.applyTo(three));
      expect(_ids(restored.layout), ['home', 'b', 'c']);
    });

    test('a rename is undone by the old label', () {
      final two = run(blank, [
        const SliceEdit(DocumentAddress(), [AddScreen(id: 'tv', label: 'TV')]),
      ]);
      final edit = Edit([
        const SliceEdit(ScreenAddress('tv'), [RenameScreen('Lounge')]),
      ]);
      final renamed = edit.applyTo(two);
      expect(renamed.layout.screen('tv')!.root.name, 'Lounge');
      expect(
        edit.undoing(two).applyTo(renamed).layout.screen('tv')!.root.name,
        'TV',
      );
      expect(
        () => Edit([
          const SliceEdit(ScreenAddress('nope'), [RenameScreen('x')]),
        ]).applyTo(two),
        throwsA(isA<EditRefused>()),
      );
    });

    test('startup changes only what it is given, and is undone', () {
      final two = run(blank, [
        const SliceEdit(DocumentAddress(), [AddScreen(id: 'tv')]),
      ]);
      final on = Edit([
        const SliceEdit(DocumentAddress(), [SetStartup(screenId: 'tv')]),
      ]).applyTo(two);
      expect(on.layout.startup.screen, 'tv');
      final remember = Edit([
        const SliceEdit(DocumentAddress(), [SetStartup(remember: true)]),
      ]);
      final remembered = remember.applyTo(on);
      expect(remembered.layout.startup.screen, 'tv');
      expect(remembered.layout.startup.remember, isTrue);
      expect(
        remember.undoing(on).applyTo(remembered).layout.startup,
        on.layout.startup,
      );
      expect(
        () => Edit([
          const SliceEdit(DocumentAddress(), [SetStartup(screenId: 'nope')]),
        ]).applyTo(two),
        throwsA(isA<EditRefused>()),
      );
    });

    test(
      'a copy carries the pictures of its nodes, and one undo removes it',
      () {
        final two = run(blank, [
          const SliceEdit(DocumentAddress(), [
            AddScreen(id: 'tv', label: 'TV'),
          ]),
        ]);
        final root = two.layout.screen('tv')!.root;
        final withPicture = Document(
          layout: two.layout.copyWith(
            screens: [
              for (final screen in two.layout.screens)
                screen.id == 'tv'
                    ? screen.withRoot(
                        root.withData({
                          NodePicture.icon: NodePicture.file('a.png'),
                        }),
                      )
                    : screen,
            ],
          ),
        );
        final copy = Edit([
          const SliceEdit(ScreenAddress('tv'), [DuplicateScreen()]),
        ]);
        final after = copy.applyTo(withPicture);
        expect(after.layout.screens.map((s) => s.id), ['home', 'tv', 'tv-2']);
        expect(
          after.layout.screen('tv-2')!.root.data[NodePicture.icon],
          NodePicture.file('a.png'),
        );
        final back = copy.undoing(withPicture).applyTo(after);
        expect(back.layout.screens.map((s) => s.id), ['home', 'tv']);
      },
    );
  });
}

void historyKeptAsJson() {
  group('History as JSON', () {
    test('what a session can undo and redo comes back as it was', () {
      final history = History()
        ..recordChange('phone', _remove('a'))
        ..recordChange('phone', _remove('b'))
        ..recordUndo('phone', _add('b'))
        ..recordChange('laptop', _remove('c'));

      final back = History.fromJson(history.toJson());
      expect(back.nextUndo('phone')!.toJson(), _remove('a').toJson());
      expect(back.nextRedo('phone')!.toJson(), _add('b').toJson());
      expect(back.nextUndo('laptop')!.toJson(), _remove('c').toJson());
      expect(back.nextUndo('nobody'), isNull);
    });

    test('a session with an edit that cannot be read starts empty', () {
      final back = History.fromJson({
        'good': {
          'undo': [_remove('a').toJson()],
        },
        'bad': {
          'undo': [
            {'type': 'from-a-newer-version'},
          ],
        },
      });
      expect(back.nextUndo('good'), isNotNull);
      expect(back.nextUndo('bad'), isNull);
    });

    test('nothing, or nonsense, is an empty history', () {
      expect(History.fromJson(null).nextUndo('x'), isNull);
      expect(History.fromJson(42).nextUndo('x'), isNull);
    });
  });
}
