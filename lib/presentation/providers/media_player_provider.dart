import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/device/android_media_service.dart';
import '../../domain/models/media_track.dart';
import '../../services/interfaces/media_service.dart';
import 'service_providers.dart';

class MediaPlayerState {
  const MediaPlayerState({
    required this.track,
    required this.position,
    required this.playing,
    required this.connected,
    this.isExternalControl = false,
    this.hasNotificationAccess = false,
    this.sourceApp,
  });

  final MediaTrack track;
  final Duration position;
  final bool playing;
  final bool connected;
  final bool isExternalControl;
  final bool hasNotificationAccess;
  final String? sourceApp;

  double get progress {
    final total = track.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  static const Object _unset = Object();

  MediaPlayerState copyWith({
    MediaTrack? track,
    Duration? position,
    bool? playing,
    bool? connected,
    bool? isExternalControl,
    bool? hasNotificationAccess,
    Object? sourceApp = _unset,
  }) {
    return MediaPlayerState(
      track: track ?? this.track,
      position: position ?? this.position,
      playing: playing ?? this.playing,
      connected: connected ?? this.connected,
      isExternalControl: isExternalControl ?? this.isExternalControl,
      hasNotificationAccess:
          hasNotificationAccess ?? this.hasNotificationAccess,
      sourceApp: identical(sourceApp, _unset)
          ? this.sourceApp
          : sourceApp as String?,
    );
  }
}

/// Controla una sesión multimedia externa real. En plataformas sin integración
/// se conserva el estado vacío y no se simula una lista de reproducción.
class MediaPlayerController extends StateNotifier<MediaPlayerState> {
  MediaPlayerController(this._service)
    : super(
        MediaPlayerState(
          track: const MediaTrack(
            id: 'none',
            title: 'Sin reproducción',
            artist: 'No hay sesión multimedia activa',
            duration: Duration.zero,
          ),
          position: Duration.zero,
          playing: false,
          connected: false,
          isExternalControl: _service is AndroidMediaService,
        ),
      ) {
    _trackSubscription = _service.currentTrackStream.listen((track) {
      state = state.copyWith(track: track);
    });
    _positionSubscription = _service.positionStream.listen((position) {
      state = state.copyWith(position: position);
    });
    if (_service is AndroidMediaService) {
      final snap = _service.latestSnapshot;
      state = state.copyWith(
        track: snap.track,
        position: snap.position,
        playing: snap.playing,
        connected: snap.connected,
        isExternalControl: true,
        hasNotificationAccess: snap.hasNotificationAccess,
        sourceApp: snap.sourceApp,
      );
      _externalSubscription = _service.snapshotStream.listen((snapshot) {
        state = state.copyWith(
          track: snapshot.track,
          position: snapshot.position,
          playing: snapshot.playing,
          connected: snapshot.connected,
          isExternalControl: true,
          hasNotificationAccess: snapshot.hasNotificationAccess,
          sourceApp: snapshot.sourceApp,
        );
      });
      unawaited(_service.refreshState());
    }
  }

  final MediaService _service;
  late final StreamSubscription<MediaTrack> _trackSubscription;
  late final StreamSubscription<Duration> _positionSubscription;
  StreamSubscription<ExternalMediaSnapshot>? _externalSubscription;

  Future<void> togglePlay() async {
    if (state.playing) {
      await _service.pause();
      state = state.copyWith(playing: false);
    } else {
      final result = await _service.play();
      if (result.isReady) state = state.copyWith(playing: true);
    }
  }

  Future<void> pause() async {
    await _service.pause();
    state = state.copyWith(playing: false);
  }

  Future<void> next() async {
    await _service.next();
    if (_service is! AndroidMediaService) return;
  }

  Future<void> previous() async {
    await _service.previous();
    if (_service is! AndroidMediaService) return;
  }

  Future<void> refreshExternalSession() async {
    final service = _service;
    if (service is AndroidMediaService) {
      await service.refreshState();
    }
  }

  Future<void> openNotificationAccessSettings() async {
    final service = _service;
    if (service is AndroidMediaService) {
      await service.openNotificationListenerSettings();
    }
  }

  @override
  void dispose() {
    _trackSubscription.cancel();
    _positionSubscription.cancel();
    _externalSubscription?.cancel();

    super.dispose();
  }
}

final mediaPlayerProvider =
    StateNotifierProvider<MediaPlayerController, MediaPlayerState>((ref) {
      return MediaPlayerController(ref.watch(mediaServiceProvider));
    });
