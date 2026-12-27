enum MediaCommand { playPause, next, previous }

class NowPlaying {
  const NowPlaying({
    required this.packageName,
    required this.appLabel,
    required this.playing,
    this.title,
    this.artist,
    this.artPath,
  });

  final String packageName, appLabel;
  final bool playing;
  final String? title, artist, artPath;
}

abstract interface class MediaPlayer {
  Future<NowPlaying?> nowPlaying();
  Stream<void> get nowPlayingChanged;
  Future<void> sendMediaCommand(MediaCommand command);
}
