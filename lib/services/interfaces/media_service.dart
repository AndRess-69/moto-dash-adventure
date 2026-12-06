import '../../domain/models/media_track.dart';
import '../../domain/models/service_state.dart';

abstract class MediaService {
  Stream<MediaTrack> get currentTrackStream;

  Stream<Duration> get positionStream;

  Future<ServiceState<MediaTrack>> play();

  Future<void> pause();

  Future<void> next();

  Future<void> previous();
}
