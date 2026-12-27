import 'package:flutter_test/flutter_test.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_editor/settings/user_node_form.dart';
import 'package:openlauncher_engine/kernel/operations.dart';
import 'package:openlauncher_testing/things.dart';

void main() {
  test('the form keeps what it does not show, and makes actions', () {
    final operations = [
      Operation(
        address: 'os://apps/launch',
        label: 'Open an app',
        args: const {'package': []},
        run: (run) async => null,
      ),
      Operation(
        address: 'os://media/command',
        label: 'Tell the media player',
        args: const {
          'command': ['next', 'previous'],
        },
        run: (run) async => null,
      ),
    ];
    final made = thing(
      id: 'plex',
      category: 'shortcut',
      label: 'Plex',
      data: {'text': 'Plex', 'colour': 'orange'},
      actions: {
        'open': Action(
          operation: 'os://apps/launch',
          bound: {'package': 'com.plexapp'},
          label: 'Open',
          icon: 'play',
        ),
        'tell': Action(
          operation: 'os://media/command',
          args: {
            'command': ['next', 'previous'],
          },
        ),
      },
    );
    final form = userNodeToForm(made);
    expect(
      userNodeFromForm(form, operations, was: made).toJson(),
      made.toJson(),
    );
    final bound = userNodeFromForm(
      {
        ...form,
        'type': 'http',
        'url': 'http://x.test',
        'actions': [
          {
            'name': 'skip',
            'operation': 'os://media/command',
            'with:command': 'next',
          },
          {'name': 'skip', 'operation': 'os://apps/launch'},
          {'name': '', 'operation': 'os://apps/launch'},
        ],
      },
      operations,
      was: made,
    );
    expect(bound.actions, const {
      'skip': Action(
        operation: 'os://media/command',
        bound: {'command': 'next'},
      ),
    });
    expect(bound.source?.resolved?.every, 60);
    expect(bound.data, {'colour': 'orange'});
  });
}
