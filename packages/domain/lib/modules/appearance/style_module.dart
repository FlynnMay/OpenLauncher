import 'package:openlauncher_domain/fields/field.dart';
import 'package:openlauncher_domain/modules/module.dart';
import 'package:openlauncher_domain/modules/module_registry.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/style/box_style.dart';
import 'package:openlauncher_domain/style/style.dart';

class StyleModule extends ModuleType {
  const StyleModule() : super('style', 'Style');

  @override
  List<Field> get fields => [
    for (final prop in styleProps)
      if (!scrollbarStyle.contains(prop.key)) prop,
  ];
}

const styleModule = StyleModule();

extension NodeStyle on Node {
  Style get style => values(styleModule.name) ?? const {};

  BoxStyle get box => BoxStyle.of(style);

  Node styled(Style style) =>
      withModule(styleModule.name, style.isEmpty ? null : style);

  List<String> get styleKeys => [
    ...boxStyle,
    ...visual?.styleKeys ?? textStyle,
  ];
}
