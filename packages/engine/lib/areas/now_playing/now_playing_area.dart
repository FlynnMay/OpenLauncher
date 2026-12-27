import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:openlauncher_engine/kernel/area.dart';
import 'package:openlauncher_engine/kernel/capabilities.dart';
import 'package:openlauncher_engine/kernel/host_link.dart';
import 'package:openlauncher_engine/kernel/operations.dart';

final nowPlayingArea = Area(
  'now_playing',
  operations: (ref) => [
    Operation(
      address: 'os://media/command',
      label: 'Tell the media player',
      args: {
        'command': [for (final command in MediaCommand.values) command.name],
      },
      requiredArgs: const {'command'},
      run: (call) => ref
          .needed((has) => has.mediaPlayer)
          .sendMediaCommand(
            MediaCommand.values.byName(call.required('command')),
          ),
    ),
  ],
  sources: {'os://media': _media},
  report: (ref, report) =>
      report.copyWith(nowPlaying: _toReport(ref.watch(nowPlayingProvider))),
);

final _devicePlayingProvider =
    AsyncNotifierProvider<Watched<NowPlaying?>, NowPlaying?>(
      () => Watched(
        (has) async => has.mediaPlayer?.nowPlaying(),
        (has) => has.mediaPlayer?.nowPlayingChanged,
      ),
    );

final nowPlayingProvider = Provider<NowPlaying?>(
  (ref) => switch (ref.watch(observedReportProvider).value) {
    final observed? => _reported(observed.nowPlaying),
    null => ref.watch(_devicePlayingProvider).value,
  },
);

Map<String, Object?>? _toReport(NowPlaying? playing) => playing == null
    ? null
    : {
        'package': playing.packageName,
        'app': playing.appLabel,
        'title': playing.title,
        'artist': playing.artist,
        'playing': playing.playing,
        'art': playing.artPath,
      };

NowPlaying? _reported(Map<String, Object?>? json) => json == null
    ? null
    : NowPlaying(
        packageName: '${json['package']}',
        appLabel: '${json['app']}',
        title: json['title'] as String?,
        artist: json['artist'] as String?,
        artPath: json['art'] as String?,
        playing: json['playing'] == true,
      );

Object? _media(Ref ref, bool watch) {
  final playing = ref.watch(nowPlayingProvider);
  if (playing == null) return const {'text': null, 'playing': false};
  return {
    'text': playing.title ?? playing.appLabel,
    'title': playing.title,
    'artist': playing.artist,
    'app': playing.appLabel,
    'playing': playing.playing,
    'art': playing.artPath,
  };
}
