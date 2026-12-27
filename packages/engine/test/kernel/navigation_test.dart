import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_engine/view/focus/navigation.dart';

NavSpot<String> _at(
  String id,
  double x,
  double y, [
  List<String> containers = const ['g'],
]) => NavSpot(id, Rect.fromLTWH(x * 100, y * 100, 80, 60), containers);

String? _go(String from, NavDirection direction, List<NavSpot<String>> spots) =>
    navigate(spots.firstWhere((s) => s.id == from), spots, direction)?.id;

void main() {
  test('kinship of containers', () {
    expect(navKinship(['g', 'a'], ['g', 'a']), NavKinship.same);
    expect(navKinship(['g', 'a'], ['g', 'a', 'x']), NavKinship.child);
    expect(navKinship(['g', 'a'], ['g']), NavKinship.parent);
    expect(navKinship(['g', 'a'], ['g', 'b']), NavKinship.other);
    expect(navKinship(['g', 'a'], ['g', 'b', 'x']), NavKinship.other);
    expect(navKinship(['g'], []), NavKinship.other);
    expect(navKinship(['g'], ['left']), NavKinship.other);
  });

  group('within one container', () {
    final grid = [
      _at('a', 0, 0),
      _at('b', 1, 0),
      _at('c', 2, 0),
      _at('d', 0, 1),
      _at('e', 1, 1),
    ];

    test('goes to the neighbour in line', () {
      expect(_go('a', NavDirection.right, grid), 'b');
      expect(_go('c', NavDirection.left, grid), 'b');
      expect(_go('b', NavDirection.down, grid), 'e');
      expect(_go('e', NavDirection.up, grid), 'b');
    });

    test('goes nowhere when nothing lies that way', () {
      expect(_go('a', NavDirection.left, grid), isNull);
      expect(_go('a', NavDirection.up, grid), isNull);
      expect(_go('d', NavDirection.down, grid), isNull);
    });

    test('takes the nearest when nothing is in line', () {
      expect(_go('c', NavDirection.down, grid), 'e');
      expect(_go('e', NavDirection.right, grid), 'c');
    });

    test('prefers what is in line over what is merely close', () {
      final spots = [_at('a', 0, 0), _at('far', 4, 0), _at('near', 1, 1)];
      expect(_go('a', NavDirection.right, spots), 'far');
    });
  });

  group('between containers', () {
    final spots = [
      _at('loose0', 0, 0),
      _at('p0', 1, 0, ['g', 'p']),
      _at('q0', 2, 0, ['g', 'p', 'q']),
      _at('p1', 3, 0, ['g', 'p']),
      _at('s0', 4, 0, ['g', 's']),
      _at('loose1', 5, 0),
    ];

    test('the same container comes first, even past something nearer', () {
      expect(_go('p0', NavDirection.right, spots), 'p1');
      expect(_go('p1', NavDirection.left, spots), 'p0');
    });

    test(
      'then a container inside, then the container around, then any other',
      () {
        final noP1 = spots.where((s) => s.id != 'p1').toList();
        expect(_go('p0', NavDirection.right, noP1), 'q0');
        expect(_go('p1', NavDirection.right, spots), 'loose1');
        final noLoose = spots.where((s) => s.id != 'loose1').toList();
        expect(_go('p1', NavDirection.right, noLoose), 's0');
      },
    );

    test('from the global container, containers on it are entered at their nearest entity', () {
      expect(_go('loose0', NavDirection.right, spots), 'loose1');
      final alone = spots.where((s) => s.id != 'loose1').toList();
      expect(_go('loose0', NavDirection.right, alone), 'p0');
    });

    test('leaving a container, straight ahead beats the container around off to the side', () {
      final stacked = [
        _at('corner', 0, 0),
        _at('a0', 3, 1, ['g', 'a']),
        _at('b0', 3, 2, ['g', 'b']),
        _at('b1', 4, 2, ['g', 'b']),
      ];
      expect(_go('b0', NavDirection.up, stacked), 'a0');
      final askew = [
        _at('corner', 0, 0),
        _at('a0', 6, 1, ['g', 'a']),
        _at('b0', 3, 2, ['g', 'b']),
      ];
      expect(_go('b0', NavDirection.up, askew), 'corner');
    });

    test('from an inner container, out to the container around it', () {
      expect(_go('q0', NavDirection.right, spots), 'p1');
      expect(_go('q0', NavDirection.left, spots), 'p0');
    });
  });
}
