import 'package:meta/meta.dart';
import 'package:openlauncher_domain/json/json_read.dart';
import 'package:openlauncher_domain/nodes/node.dart';
import 'package:openlauncher_domain/nodes/node_values.dart';

@immutable
class DeviceReport {
  const DeviceReport({
    this.nodes = const [],
    this.visuals = const [],
    this.widgetProviders = const [],
    this.update = const {},
    this.access = const {},
    this.nowPlaying,
  });

  factory DeviceReport.fromJson(Json json) => DeviceReport(
    nodes: jsonList(json, 'nodes', Node.fromJson),
    visuals: jsonList(json, 'visuals', jsonStringKeyed),
    widgetProviders: jsonList(json, 'widgetProviders', jsonStringKeyed),
    update: jsonStringKeyed(json['update']),
    access: {
      for (final MapEntry(:key, :value) in jsonObject(json['access']).entries)
        if (value is bool) key: value,
    },
    nowPlaying: json['nowPlaying'] == null
        ? null
        : jsonStringKeyed(json['nowPlaying']),
  );

  final List<Node> nodes;
  final List<Json> visuals;
  final List<Json> widgetProviders;
  final Json update;
  final Map<String, bool> access;
  final Json? nowPlaying;

  DeviceReport copyWith({
    List<Json>? visuals,
    List<Json>? widgetProviders,
    Json? update,
    Map<String, bool>? access,
    Json? nowPlaying,
  }) => DeviceReport(
    nodes: nodes,
    visuals: visuals ?? this.visuals,
    widgetProviders: widgetProviders ?? this.widgetProviders,
    update: update ?? this.update,
    access: access ?? this.access,
    nowPlaying: nowPlaying ?? this.nowPlaying,
  );

  Json toJson() => {
    'nodes': [for (final node in nodes) node.toJson()],
    'visuals': visuals,
    'widgetProviders': widgetProviders,
    'update': update,
    'access': access,
    'nowPlaying': nowPlaying,
  };

  static const _upload = 'upload:';

  static String upload(String name) => '$_upload$name';

  static String? uploadName(String picture) =>
      picture.startsWith(_upload) ? picture.substring(_upload.length) : null;

  Set<String> get pictures => {
    for (final node in nodes)
      if (node.data[NodePicture.icon] case final String picture) picture,
    ?cover,
  };

  Set<String> get uploads => {
    for (final picture in pictures) ?uploadName(picture),
  };

  String? get cover => nowPlaying?['art'] as String?;

  DeviceReport withPictures({
    required Object? Function(Node node, String picture) icon,
    required Object? Function(String cover) cover,
  }) => DeviceReport(
    nodes: [
      for (final node in nodes)
        switch (node.data[NodePicture.icon]) {
          final String picture => node.withData({
            NodePicture.icon: icon(node, picture),
          }),
          _ => node,
        },
    ],
    visuals: visuals,
    widgetProviders: widgetProviders,
    update: update,
    access: access,
    nowPlaying: switch (this.cover) {
      final path? => {...?nowPlaying, 'art': cover(path)},
      null => nowPlaying,
    },
  );
}
