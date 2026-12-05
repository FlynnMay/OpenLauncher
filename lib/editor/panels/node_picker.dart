import 'package:flutter/material.dart';
import 'package:openlauncher/editor/controls/controls.dart';
import 'package:openlauncher/features/home/node_thumbnail.dart';
import 'package:openlauncher_domain/nodes/node.dart';

/// Lets the user choose one of [entities]; null if they choose none.
Future<Node?> pickNode(
  BuildContext context, {
  required String title,
  required List<Node> nodes,
}) => showDialog<Node>(
  context: context,
  builder: (_) => _NodePicker(title: title, nodes: nodes),
);

class _NodePicker extends StatefulWidget {
  const _NodePicker({required this.title, required this.nodes});

  final String title;
  final List<Node> nodes;

  @override
  State<_NodePicker> createState() => _NodePickerState();
}

class _NodePickerState extends State<_NodePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final nodes = [
      for (final node in widget.nodes)
        if (node.name.toLowerCase().contains(query)) node,
    ];
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GridView(
                gridDelegate: pictureTileGrid,
                children: [
                  for (final node in nodes)
                    PictureTile(
                      label: node.name,
                      picture: NodeThumbnail(node: node, padding: 4),
                      backed: !NodeThumbnail.isBare(node),
                      onTap: () => Navigator.pop(context, node),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
