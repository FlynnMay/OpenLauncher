import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_domain/edits/prefab_edits.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/nodes.dart';
import 'package:openlauncher_domain/prefabs/prefab.dart';
import 'package:openlauncher_editor/controls/choice_box.dart';
import 'package:openlauncher_editor/controls/commit_field.dart';
import 'package:openlauncher_editor/controls/labelled_row.dart';
import 'package:openlauncher_editor/controls/option_fields.dart';
import 'package:openlauncher_editor/controls/section.dart';
import 'package:openlauncher_editor/editing/actions.dart';
import 'package:openlauncher_editor/editing/editing.dart';
import 'package:openlauncher_editor/editing/prefab_actions.dart';
import 'package:openlauncher_editor/modules/visibility_editor.dart';
import 'package:openlauncher_editor/settings/style_settings.dart';
import 'package:openlauncher_engine/kernel/config.dart';
import 'package:openlauncher_engine/kernel/prefabs.dart';

List<Field> _optionsOf(Node part) => part.visual?.fields ?? const [];

List<String> _styleOf(Node part) => part.visual?.styleKeys ?? const [];

ModuleValues _visualOf(Node part) =>
    part.visual == null ? const {} : part.values(part.visual!.name) ?? const {};

class InstanceSettings extends StatelessWidget {
  const InstanceSettings({
    super.key,
    required this.prefabs,
    required this.item,
    required this.onVariant,
    required this.onOverride,
    required this.onResetOverrides,
    this.onOpen,
    this.onUnpack,
  });

  final Map<String, Prefab> prefabs;
  final Node item;

  final void Function(String variant) onVariant;

  final void Function(String part, String module, Map<String, Object?> values)
  onOverride;

  final VoidCallback onResetOverrides;

  final VoidCallback? onOpen;

  final VoidCallback? onUnpack;

  void _override(String part, Map<String, Object?> values, [String? module]) {
    if (module != null) onOverride(part, module, values);
  }

  @override
  Widget build(BuildContext context) {
    final prefab = prefabs[item.prefab];
    final theme = Theme.of(context);
    final own = '${item.id}/';
    final parts = {
      for (final part in resolved(item, prefabs).all.skip(1))
        if (!part.isContainer && part.id.startsWith(own))
          part.id.substring(own.length): part,
    };
    final base = {
      for (final part in resolved(
        item.copyWith(overrides: const Overrides()),
        prefabs,
      ).all.skip(1))
        if (part.id.startsWith(own)) part.id.substring(own.length): part,
    };
    return Section('Prefab', [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          spacing: 8,
          children: [
            Icon(prefabIcon, size: 18, color: theme.colorScheme.primary),
            Expanded(
              child: Text(
                prefab?.name ?? 'Missing prefab "${item.prefab}"',
                style: theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
      ),
      Wrap(
        spacing: 8,
        children: [
          if (prefab != null && onOpen != null)
            OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Open'),
            ),
          if (onUnpack != null)
            TextButton(onPressed: onUnpack, child: const Text('Unpack')),
        ],
      ),
      if (prefab != null) ...[
        if (prefab.variants.isNotEmpty)
          LabelledRow(
            'Variant',
            ChoiceBox<String>(
              value: prefab.variantOf(item),
              choices: {
                for (final MapEntry(:key, :value) in prefab.variants.entries)
                  key: value.label.isEmpty ? key : value.label,
              },
              onChanged: onVariant,
            ),
          ),
        for (final MapEntry(key: id, value: part) in parts.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(id, style: theme.textTheme.labelLarge),
          ),
          VisibilityFields(
            visible: part.modules['visibility']?['visible'],
            keep: part.keep,
            onVisible: (visible) => _override(id, {
              'visible':
                  visible ==
                      (base[id]!.hidden ? false : base[id]!.visibleWhen ?? true)
                  ? null
                  : visible,
            }, 'visibility'),
            onKeep: (keep) => _override(id, {
              'keep': keep == base[id]!.keep ? null : keep,
            }, 'visibility'),
          ),
          ...optionFields(
            options: _optionsOf(part),
            values: _visualOf(part),
            onChanged: (next) => _override(id, {
              for (final option in _optionsOf(part))
                option.key: next[option.key] == _visualOf(base[id]!)[option.key]
                    ? null
                    : next[option.key] ?? option.defaultValue ?? '',
            }, part.visual?.name),
          ),
          ...styleFields(
            keys: _styleOf(part),
            style: part.style,
            onChanged: (key, value) => _override(id, {
              key: base[id]!.style[key] == value ? null : value,
            }, styleModule.name),
          ),
        ],
        if (item.overrides.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onResetOverrides,
              child: const Text('Reset to prefab'),
            ),
          ),
      ],
    ]);
  }
}

class OverrideList extends StatelessWidget {
  const OverrideList({super.key, required this.set, required this.onReverted});

  final Map<String, Object?> set;

  final void Function(String? module, String? key) onReverted;

  static const _sizing = {
    'w': 'Width',
    'h': 'Height',
    'x': 'X',
    'y': 'Y',
    'flex': 'Flex',
    'aspect': 'Aspect ratio',
    'keep': 'Keep space when hidden',
  };

  String _label(String module, String key) => module == sizingModule.name
      ? _sizing[key] ?? key
      : moduleNamed(module)?.fields
                .where((field) => field.key == key)
                .firstOrNull
                ?.label ??
            key;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(String label, String? section, String? key) => Row(
      children: [
        Expanded(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        IconButton(
          tooltip: 'Revert',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.undo, size: 18),
          onPressed: () => onReverted(section, key),
        ),
      ],
    );
    final rows = [
      for (final MapEntry(key: module, :value) in modulesFromJson(
        set['modules'],
      ).entries)
        for (final key in value.keys)
          row(
            '${moduleNamed(module)?.label ?? module}: ${_label(module, key)}',
            module,
            key,
          ),
      if (set.containsKey('transform')) row('Transform', null, 'transform'),
    ];
    if (rows.isEmpty) {
      return Text('None', style: theme.textTheme.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...rows,
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => onReverted(null, null),
            child: const Text('Revert all'),
          ),
        ),
      ],
    );
  }
}

String _used(WidgetRef ref, Prefab prefab) {
  final config = ref.watch(configProvider).value;
  final count = config == null
      ? 0
      : instancesOf(prefab.id, config.layout, config.prefabs);
  return count == 1 ? '1 instance' : '$count instances';
}

bool _edited(WidgetRef ref, Prefab prefab) =>
    ref
        .watch(configProvider)
        .value
        ?.prefabs
        .any((own) => own.id == prefab.id) ??
    false;

class PrefabList extends ConsumerWidget {
  const PrefabList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefabs = ref.watch(prefabsProvider);
    return Section('Prefabs', open: false, [
      for (final prefab in prefabs.values)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(prefab.name),
          subtitle: Text(
            [
              _used(ref, prefab),
              if (ref.watch(shippedByProvider(prefab.id)) case final pack?)
                _edited(ref, prefab) ? '$pack, modified' : pack,
            ].join(' · '),
          ),
          onTap: () => openPrefab(ref, prefab.id),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Open ${prefab.name}',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () => openPrefab(ref, prefab.id),
              ),
              _PrefabMenu(prefab),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => newPrefab(context, ref),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New prefab'),
        ),
      ),
    ]);
  }
}

class _PrefabMenu extends ConsumerWidget {
  const _PrefabMenu(this.prefab);

  final Prefab prefab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pack = ref.watch(shippedByProvider(prefab.id));
    return PopupMenuButton<void Function()>(
      tooltip: 'More',
      iconSize: 18,
      onSelected: (does) => does(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => duplicatePrefab(context, ref, prefab),
          child: const Text('Duplicate'),
        ),
        PopupMenuItem(
          value: () => renamePrefab(context, ref, prefab),
          child: const Text('Rename'),
        ),
        if (pack == null || _edited(ref, prefab))
          PopupMenuItem(
            value: () => deletePrefab(context, ref, prefab),
            child: Text(pack == null ? 'Delete' : 'Revert to $pack'),
          ),
      ],
    );
  }
}

class PrefabDetails extends ConsumerWidget {
  const PrefabDetails({super.key, required this.prefab});

  final Prefab prefab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pack = ref.watch(shippedByProvider(prefab.id));
    return Section('Prefab', [
      CommitField(
        label: 'Name',
        value: prefab.name,
        onChanged: (name) {
          if (name.isEmpty) return;
          editDocument(
            context,
            ref,
            (doc) => doc.prefab(prefab.id).save(prefab.copyWith(name: name)),
          );
        },
      ),
      Text(_used(ref, prefab), style: Theme.of(context).textTheme.bodySmall),
      Wrap(
        spacing: 8,
        children: [
          TextButton(
            onPressed: () => duplicatePrefab(context, ref, prefab),
            child: const Text('Duplicate'),
          ),
          if (pack == null || _edited(ref, prefab))
            TextButton(
              onPressed: () => deletePrefab(context, ref, prefab),
              child: Text(pack == null ? 'Delete' : 'Revert to $pack'),
            ),
        ],
      ),
    ]);
  }
}
