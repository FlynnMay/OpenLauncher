import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/expressions/expressions.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/sources/sources.dart';
import 'package:openlauncher_domain/tree/tree.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/settings/user_node_form.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/node_registry.dart';
import 'package:openlauncher_engine/kernel/resolver.dart';

class ValuesSettings extends ConsumerWidget {
  const ValuesSettings({super.key, required this.nodes, required this.onNodes});

  final List<Node> nodes;
  final void Function(List<Node> nodes) onNodes;

  static const _mostParts = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final operations = ref.watch(operationsProvider).all;
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget reading(String path, Object? value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: SelectableText('{{$path}}', style: small)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              valueText(value),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
    return Section('Values', open: false, [
      const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text(
          'Use a value in any text field as {{name}}; it updates live.',
        ),
      ),
      for (final node in ref.watch(nodesProvider).value ?? const <Node>[])
        if (node.source != null && nodes.byId(node.id) == null)
          reading(
            node.id,
            ref.watch(valueProvider((root: node.id, reader: null))),
          ),
      const SizedBox(height: 12),
      const Divider(height: 24),
      ListField(
        option: userNodeOptions(operations),
        records: [for (final node in nodes) userNodeToForm(node)],
        onChanged: (told) {
          final taken = {...reservedIds, for (final node in nodes) node.id};
          onNodes([
            for (final one in told)
              userNodeFromForm(
                {
                  'id': () {
                    final id = freeId(slugOf('${one['name']}', 'value'), taken);
                    taken.add(id);
                    return id;
                  }(),
                  ...one,
                },
                operations,
                was: nodes.byId('${one['id']}'),
              ),
          ]);
        },
        after: (one) {
          final id = '${one['id']}';
          final node = nodes.byId(id)!;
          final url = '${node.source?.inline?['url'] ?? ''}';
          final asked = node.source?.inline != null;
          final address = WebFetch.addressOf(url);
          return [
            if (asked && url.isNotEmpty && address == null)
              Text(
                'Must start with http:// or https://',
                style: small?.copyWith(color: theme.colorScheme.error),
              ),
            ...switch (valuePaths(
              id,
              ref.watch(valueProvider((root: id, reader: null))),
            )) {
              final parts when parts.values.every((part) => part == null) => [
                reading(id, null),
                if (asked && address != null)
                  Text('No data received yet.', style: small),
              ],
              final parts => [
                for (final MapEntry(key: path, :value) in parts.entries.take(
                  _mostParts,
                ))
                  reading(path, value),
                if (parts.length > _mostParts)
                  Text('and ${parts.length - _mostParts} more', style: small),
              ],
            },
          ];
        },
      ),
    ]);
  }
}
