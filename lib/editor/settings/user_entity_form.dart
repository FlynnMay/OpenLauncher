import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher_domain/entities/entities.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/field.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/sources/http_feed.dart';

// Form values of `kind`.
const _text = 'text', _web = 'http';

String _kind(Map<String, Object?> one) => '${one['kind'] ?? _web}';

// A bound argument's key in an action's form row.
const _with = 'with:';

/// The editor's form for the user's entities, over [userEntityToForm]. An
/// action is offered [operations] to run.
Field userEntityOptions(Iterable<Operation> operations) => Field(
  'entities',
  'Add entity',
  FieldKind.list,
  heading: 'name',
  asks: 'Entity name',
  blank: const {'name': 'Value'},
  max: maxUserEntities,
  fields: (one) => [
    const Field('name', 'Name', FieldKind.text),
    Field(
      'kind',
      'Source',
      FieldKind.choice,
      defaultValue: _web,
      choices: {
        _web: 'URL (JSON)',
        _text: 'Static text',
        // A feed written by hand is kept.
        if (!const {_web, _text}.contains(_kind(one))) _kind(one): _kind(one),
      },
    ),
    Field('text', 'Text', FieldKind.text, when: (one) => _kind(one) == _text),
    Field('url', 'URL', FieldKind.text, when: (one) => _kind(one) == _web),
    // Polled by the TV while something shows it.
    Field(
      'every',
      'Refresh interval (s)',
      FieldKind.number,
      defaultValue: 60,
      min: HttpFeed.minEvery,
      max: 3600,
      step: 10,
      when: (one) => _kind(one) == _web,
    ),
    Field(
      'actions',
      'Add action',
      FieldKind.list,
      heading: 'name',
      asks: 'Action name',
      blank: {'name': 'do', 'run': operations.firstOrNull?.address},
      fields: (action) => _actionFields(action, operations),
    ),
  ],
);

List<Field> _actionFields(
  Map<String, Object?> action,
  Iterable<Operation> operations,
) => [
  Field(
    'run',
    'Operation',
    FieldKind.choice,
    choices: {
      // Keeps one this build does not know.
      if (action['run'] case final String run) run: run,
      for (final operation in operations) operation.address: operation.label,
    },
  ),
  const Field('label', 'Label', FieldKind.text),
  const Field('icon', 'Icon', FieldKind.icon),
  // What is left empty, the act may say.
  ...argFields(
    _argsOf(operations, action['run']),
    keyPrefix: _with,
    free: FieldKind.template,
    unset: 'Set by the action',
  ),
];

Map<String, List<String>> _argsOf(
  Iterable<Operation> operations,
  Object? name,
) =>
    operations
        .where((operation) => operation.address == name)
        .firstOrNull
        ?.args ??
    const {};

/// [entity] as a row of the form.
Map<String, Object?> userEntityToForm(Node entity) => {
  'id': entity.id,
  'name': entity.name,
  'kind': switch (entity.feed) {
    null => _text,
    Feed(:final inline?) when inline['url'] is String => _web,
    final feed => '${feed.toJson()}',
  },
  if (entity.feed?.inline case final inline? when inline['url'] is String) ...{
    'url': inline['url'],
    'every': inline['every'],
  },
  if (entity.feed == null) 'text': entity.data[_text],
  'actions': [
    for (final MapEntry(key: name, value: action) in entity.actions.entries)
      _actionToForm(name, action),
  ],
};

Map<String, Object?> _actionToForm(String name, EntityAction action) => {
  'name': name,
  'run': action.run,
  if (action.label.isNotEmpty) 'label': action.label,
  if (action.icon.isNotEmpty) 'icon': action.icon,
  for (final MapEntry(:key, :value) in action.bound.entries)
    '$_with$key': value,
};

/// The node a form row describes. What the form does not show is kept from
/// [was], the node the row was made from.
Node userEntityFromForm(
  Map<String, Object?> one,
  Iterable<Operation> operations, {
  Node? was,
}) {
  final kind = _kind(one);
  final name = '${one['name'] ?? ''}'.trim();
  final label = name.isEmpty ? '${one['id']}' : name;
  return Node(
        id: '${one['id']}',
        name: label,
        category: was?.category ?? userCategory,
        inbox: was?.inbox ?? false,
      )
      .withData({
        for (final MapEntry(:key, :value) in (was?.data ?? const {}).entries)
          if (key != _text) key: value,
        if (kind == _text) _text: '${one['text'] ?? ''}',
        deviceNameKey: label,
      })
      .withFeed(switch (kind) {
        _text => null,
        _web => Feed.inline({
          'url': '${one['url'] ?? ''}',
          'every': switch (one['every']) {
            final num every => every.toInt().clamp(
              HttpFeed.minEvery,
              HttpFeed.maxEvery,
            ),
            _ => 60,
          },
        }),
        _ => was?.feed,
      })
      .withActions(_actionsFromForm(one['actions'], operations));
}

Map<String, EntityAction> _actionsFromForm(
  Object? rows,
  Iterable<Operation> operations,
) {
  final actions = <String, EntityAction>{};
  for (final row in rows is List<Object?> ? rows : const []) {
    if (row is! Map) continue;
    final called = '${row['name'] ?? ''}'.replaceAll(
      RegExp('[^A-Za-z0-9_]'),
      '',
    );
    if (called.isEmpty || actions.containsKey(called)) continue;
    if (_actionFromRow(row, operations) case final action?) {
      actions[called] = action;
    }
  }
  return actions;
}

EntityAction? _actionFromRow(Map row, Iterable<Operation> operations) {
  final run = row['run'];
  if (run is! String) return null;
  final bound = {
    for (final MapEntry(:key, :value) in row.entries)
      if (key is String &&
          key.startsWith(_with) &&
          value != null &&
          value != '')
        key.substring(_with.length): value,
  };
  return EntityAction(
    run: run,
    bound: bound,
    args: {
      for (final MapEntry(:key, :value) in _argsOf(operations, run).entries)
        if (!bound.containsKey(key)) key: value,
    },
    label: '${row['label'] ?? ''}',
    icon: '${row['icon'] ?? ''}',
  );
}
