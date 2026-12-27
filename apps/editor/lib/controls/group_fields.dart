import 'package:flutter/material.dart';

class GroupFields extends StatelessWidget {
  const GroupFields({
    super.key,
    required this.parts,
    this.label = '',
    this.help = '',
    this.columns = 1,
  });

  final String label, help;
  final int columns;
  final List<({Widget child, int span})> parts;

  List<List<({Widget child, int span})>> get rows {
    final rows = <List<({Widget child, int span})>>[];
    var used = columns;
    for (final part in parts) {
      final span = part.span.clamp(1, columns);
      if (used + span > columns) {
        rows.add([]);
        used = 0;
      }
      rows.last.add((child: part.child, span: span));
      used += span;
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(label, style: theme.textTheme.titleSmall),
            ),
          if (help.isNotEmpty) Text(help, style: theme.textTheme.bodySmall),
          for (final row in rows)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                for (final part in row)
                  Expanded(flex: part.span, child: part.child),
                if (row.fold(0, (sum, part) => sum + part.span) < columns)
                  Spacer(
                    flex: columns - row.fold(0, (sum, part) => sum + part.span),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
