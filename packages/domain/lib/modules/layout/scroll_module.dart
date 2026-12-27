import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/style/style.dart';

bool _either(Map<String, Object?> values) =>
    values['across'] == true || values['down'] == true;
bool _hasBar(Map<String, Object?> values) =>
    _either(values) && ScrollModule.bars.contains(values['bar']);

class ScrollModule extends ModuleType {
  const ScrollModule() : super('scroll', 'Scroll', needs: const ['layout']);

  static const bars = ['thumb', 'progress'];

  @override
  List<Field> get fields => [
    const Field('across', 'Horizontal scroll', FieldType.toggle),
    const Field('down', 'Vertical scroll', FieldType.toggle),
    const Field(
      'bar',
      'Scroll bar',
      FieldType.choice,
      unset: 'None',
      choices: {'thumb': 'Thumb', 'progress': 'Progress'},
      when: _either,
    ),
    const Field(
      'show',
      'Show scroll bar',
      FieldType.choice,
      defaultValue: 'always',
      choices: {'always': 'Always', 'auto': 'While scrolling'},
      when: _hasBar,
    ),
    for (final prop in styleProps)
      if (scrollbarStyle.contains(prop.key)) prop,
  ];
}

const scrollModule = ScrollModule();

extension NodeScroll on Node {
  ModuleValues get scroll => values(scrollModule.name) ?? const {};

  bool get wantsAcross => scroll['across'] == true;
  bool get wantsDown => scroll['down'] == true;

  String? get wantsBar => switch (scroll['bar']) {
    final String bar when ScrollModule.bars.contains(bar) => bar,
    _ => null,
  };

  bool get scrollbarHides => scroll['show'] == 'auto';
}
