import 'package:meta/meta.dart';
import 'package:openlauncher_domain/fields/field.dart';

typedef ModuleValues = Map<String, Object?>;

const enabledKey = 'enabled';

bool switchedOff(ModuleValues? values) => values?[enabledKey] == false;

ModuleValues mergeValues(ModuleValues under, ModuleValues over) =>
    {...under, ...over}..removeWhere((_, value) => value == null);

enum ModuleUse { anywhere, inPrefab, onScreen, generated, screenRoot }

@immutable
class ModuleType {
  const ModuleType(
    this.name,
    this.label, {
    this.visual = false,
    this.fields = const [],
    this.ownControls = const [],
    this.styleKeys = const [],
    this.instanceOwned = false,
    this.size = (1, 1),
    this.starter = const {},
    this.needs = const [],
    this.use = ModuleUse.anywhere,
    this.inLayout = false,
    this.mandatory = false,
  });

  final String name;

  final String label;

  final bool visual;

  final List<Field> fields;

  final List<Field> ownControls;

  final List<String> styleKeys;

  final bool instanceOwned;

  final (int, int) size;

  final ModuleValues starter;

  final List<String> needs;

  final ModuleUse use;

  final bool inLayout;

  final bool mandatory;

  bool get nothingWhenEmpty => mandatory || inLayout;

  ModuleValues merge(ModuleValues under, ModuleValues over) =>
      mergeValues(under, over);
}
