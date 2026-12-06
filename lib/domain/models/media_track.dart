class MediaTrack {
  const MediaTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.duration = Duration.zero,
  });

  final String id;
  final String title;
  final String artist;
  final Duration duration;

  @override
  String toString() => 'MediaTrack($title - $artist)';
}
