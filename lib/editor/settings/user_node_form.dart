import 'package:openlauncher/core/operations/operation.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/sources/source.dart';

// Form values of `type`.
const _text = 'text', _web = 'http';

String _type(Map<String, Object?> one) => '${one['type'] ?? _web}';

// A bound argument's key in an action's form row.
const _with = 'with:';

/// The editor's form for the user's entities, over [userNodeToForm]. An
/// action is offered [operations] to run.
Field userNodeOptions(Iterable<Operation> operations) => Field(
  'entities',
  'Add entity',
  FieldType.list,
  heading: 'name',
  asks: 'Entity name',
  blank: const {'name': 'Value'},
  max: maxUserNodes,
  fields: (one) => [
    const Field('name', 'Name', FieldType.text),
    Field(
      'type',
      'Source',
      FieldType.choice,
      defaultValue: _web,
      choices: {
        _web: 'URL (JSON)',
        _text: 'Static text',
        // A source written by hand is kept.
        if (!const {_web, _text}.contains(_type(one))) _type(one): _type(one),
      },
    ),
    Field('text', 'Text', FieldType.text, when: (one) => _type(one) == _text),
    Field('url', 'URL', FieldType.text, when: (one) => _type(one) == _web),
    // Polled by the TV while something shows it.
    Field(
      'every',
      'Refresh interval (s)',
      FieldType.number,
      defaultValue: 60,
      min: WebFetch.minEvery,
      max: 3600,
      step: 10,
      when: (one) => _type(one) == _web,
    ),
    Field(
      'actions',
      'Add action',
      FieldType.list,
      heading: 'name',
      asks: 'Action name',
      blank: {'name': 'do', 'operation': operations.firstOrNull?.address},
      fields: (action) => _actionFields(action, operations),
    ),
  ],
);

List<Field> _actionFields(
  Map<String, Object?> action,
  Iterable<Operation> operations,
) => [
  Field(
    'operation',
    'Operation',
    FieldType.choice,
    choices: {
      // Keeps one this build does not know.
      if (action['operation'] case final String operation) operation: operation,
      for (final operation in operations) operation.address: operation.label,
    },
  ),
  const Field('label', 'Label', FieldType.text),
  const Field('icon', 'Icon', FieldType.icon),
  // What is left empty, the step may say.
  ...argFields(
    _argsOf(operations, action['operation']),
    keyPrefix: _with,
    free: FieldType.template,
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
Map<String, Object?> userNodeToForm(Node node) => {
  'id': node.id,
  'name': node.name,
  'type': switch (node.source) {
    null => _text,
    NodeSource(:final inline?) when inline['url'] is String => _web,
    final other => '${other.toJson()}',
  },
  if (node.source?.inline case final inline? when inline['url'] is String) ...{
    'url': inline['url'],
    'every': inline['every'],
  },
  if (node.source == null) 'text': node.data[_text],
  'actions': [
    for (final MapEntry(key: name, value: action) in node.actions.entries)
      _actionToForm(name, action),
  ],
};

Map<String, Object?> _actionToForm(String name, Action action) => {
  'name': name,
  'operation': action.operation,
  if (action.label.isNotEmpty) 'label': action.label,
  if (action.icon.isNotEmpty) 'icon': action.icon,
  for (final MapEntry(:key, :value) in action.bound.entries)
    '$_with$key': value,
};

/// The node a form row describes. What the form does not show is kept from
/// [was], the node the row was made from.
Node userNodeFromForm(
  Map<String, Object?> one,
  Iterable<Operation> operations, {
  Node? was,
}) {
  final type = _type(one);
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
        if (type == _text) _text: '${one['text'] ?? ''}',
        deviceNameKey: label,
      })
      .withSource(switch (type) {
        _text => null,
        _web => NodeSource.inline({
          'url': '${one['url'] ?? ''}',
          'every': switch (one['every']) {
            final num every => every.toInt().clamp(
              WebFetch.minEvery,
              WebFetch.maxEvery,
            ),
            _ => 60,
          },
        }),
        _ => was?.source,
      })
      .withActions(_actionsFromForm(one['actions'], operations));
}

Map<String, Action> _actionsFromForm(
  Object? rows,
  Iterable<Operation> operations,
) {
  final actions = <String, Action>{};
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

Action? _actionFromRow(Map row, Iterable<Operation> operations) {
  final operation = row['operation'];
  if (operation is! String) return null;
  final bound = {
    for (final MapEntry(:key, :value) in row.entries)
      if (key is String &&
          key.startsWith(_with) &&
          value != null &&
          value != '')
        key.substring(_with.length): value,
  };
  return Action(
    operation: operation,
    bound: bound,
    args: {
      for (final MapEntry(:key, :value) in _argsOf(
        operations,
        operation,
      ).entries)
        if (!bound.containsKey(key)) key: value,
    },
    label: '${row['label'] ?? ''}',
    icon: '${row['icon'] ?? ''}',
  );
}
