import 'package:openlauncher_domain/edits/edit.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/modules/modules.dart';
import 'package:openlauncher_domain/nodes/node.dart';

sealed class Clip {
  const Clip();

  factory Clip.fromJson(Json json) => switch (json['type']) {
    NodeClip.type => NodeClip(
      Node.fromJson(jsonRequired<Map<Object?, Object?>>(json, 'node')),
      cut: jsonOptional<bool>(json, 'cut') ?? false,
    ),
    ModuleClip.type => ModuleClip(
      jsonRequired<String>(json, 'module'),
      jsonObject(json['values']),
    ),
    _ => throw const EditRefused('That is not something to paste.'),
  };

  Map<String, Object?> toJson();
}

class NodeClip extends Clip {
  const NodeClip(this.node, {this.cut = false});

  static const type = 'node';

  final Node node;
  final bool cut;

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'node': node.toJson(),
    if (cut) 'cut': true,
  };
}

class ModuleClip extends Clip {
  const ModuleClip(this.module, this.values);

  static const type = 'module';

  final String module;
  final ModuleValues values;

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'module': module,
    'values': values,
  };
}
