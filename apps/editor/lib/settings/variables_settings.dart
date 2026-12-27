import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/variables/variable.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_engine/kernel/installed_packs.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_links/host_client.dart';

class VariablesSettings extends ConsumerStatefulWidget {
  const VariablesSettings({
    super.key,
    required this.variables,
    required this.onChanged,
    this.note,
    this.exposable = false,
  });

  final Variables variables;
  final void Function(Variables variables) onChanged;

  final bool exposable;

  final String? note;

  @override
  ConsumerState<VariablesSettings> createState() => _VariablesSettingsState();
}

class _VariablesSettingsState extends ConsumerState<VariablesSettings> {
  var _expressions = <Object?>{};

  static bool _written(Object? value) =>
      value is String && value.contains('{{');

  void _take(List<Map<String, Object?>> form) {
    setState(
      () => _expressions = {
        for (final one in form)
          if (one['expression'] == true) one['name'],
      },
    );
    widget.onChanged(
      variablesFromForm([
        for (final one in form)
          hasTypedValue(one) &&
                  one['expression'] != true &&
                  _written(one['value'])
              ? ({...one}..remove('value'))
              : one,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(nodesProvider).value ?? const <Node>[];
    final premade = ref.watch(packsProvider).value?.fields ?? const {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.note case final note?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(note, style: Theme.of(context).textTheme.bodySmall),
          ),
        ListField(
          option: variableOptions(
            nodes: {for (final node in nodes) node.id: node.name},
            premade: {
              for (final MapEntry(:key, :value) in premade.entries)
                key: value.label.isEmpty ? key : value.label,
            },
            exposable: widget.exposable,
          ),
          records: [
            for (final one in variablesToForm(widget.variables))
              _expressions.contains(one['name'])
                  ? {
                      ...one,
                      'expression': true,
                      if (one['value'] case final value?) 'value': '$value',
                    }
                  : one,
          ],
          onChanged: _take,
        ),
      ],
    );
  }
}

class InstanceVariables extends ConsumerWidget {
  const InstanceVariables({
    super.key,
    required this.declared,
    required this.own,
    required this.onChanged,
  });

  final Variables declared, own;
  final void Function(Variables own) onChanged;

  static Set<String> shown(Variables declared, Variables own) => {
    for (final MapEntry(key: name, value: variable) in declared.entries)
      if (variable.exposed &&
          variable.type != VarType.nodes &&
          !variable.isConditional &&
          !(own[name]?.isConditional ?? false))
        name,
  };

  Field _option(
    String name,
    Variable variable,
    Map<String, String> nodes,
    Map<String, FieldSpec> premade,
    HostClient api,
  ) {
    final value = variable.value;
    final field = premade[variable.field];
    if (variable.type == VarType.field && field != null) {
      return field.toField(
        name,
        markRequired: variable.required,
        findAt: (_, text) => api.premadeFieldOptions(variable.field!, text),
      );
    }
    final label = variable.required ? '$name *' : name;
    return switch (variable.type) {
      VarType.number => Field(
        name,
        label,
        FieldType.number,
        min: -1000000,
        max: 1000000,
        decimal: true,
        defaultValue: value is num ? value : null,
      ),
      VarType.bool => Field(
        name,
        label,
        FieldType.toggle,
        defaultValue: value == true,
      ),
      VarType.colour => Field(
        name,
        label,
        FieldType.colour,
        defaultValue: value,
      ),
      VarType.entity => Field(
        name,
        label,
        FieldType.choice,
        unset: 'None',
        defaultValue: value,
        choices: {
          for (final saved in [value, own[name]?.value])
            if (saved is String && saved.isNotEmpty) saved: saved,
          ...nodes,
        },
      ),
      _ => Field(
        name,
        label,
        FieldType.template,
        defaultValue: value?.toString(),
      ),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = shown(declared, own);
    if (names.isEmpty) return const SizedBox.shrink();
    final nodes = {
      for (final node in ref.watch(nodesProvider).value ?? const <Node>[])
        node.id: node.name,
    };
    final premade = ref.watch(packsProvider).value?.fields ?? const {};
    final api = ref.read(hostClientProvider);
    Variables without(String name) => {...own}..remove(name);
    final fields = optionFields(
      options: [
        for (final name in names)
          _option(name, declared[name]!, nodes, premade, api),
      ],
      values: {for (final name in names) name: ?own[name]?.value},
      onChanged: (next) => onChanged({
        for (final MapEntry(key: name, value: variable) in own.entries)
          if (!names.contains(name)) name: variable,
        for (final name in names)
          if (next[name] case final value?)
            name: declared[name]!.withValue(value),
      }),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, name) in names.indexed)
          Row(
            children: [
              Expanded(child: fields[index]),
              if (own.containsKey(name))
                IconButton(
                  tooltip: 'Revert to prefab',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.undo, size: 18),
                  onPressed: () => onChanged(without(name)),
                ),
            ],
          ),
      ],
    );
  }
}
