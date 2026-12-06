import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/models/media_track.dart';
import '../../domain/models/service_state.dart';
import '../../services/interfaces/media_service.dart';

/// Estado enriquecido de la sesión multimedia externa de Android.
class ExternalMediaSnapshot {
  const ExternalMediaSnapshot({
    required this.track,
    required this.position,
    required this.playing,
    required this.connected,
    required this.hasNotificationAccess,
    this.sourceApp,
  });

  final MediaTrack track;
  final Duration position;
  final bool playing;
  final bool connected;
  final bool hasNotificationAccess;
  final String? sourceApp;
}

/// Controla reproductores externos de Android (Spotify, YouTube Music, etc.)
/// usando MediaSessionManager (cuando hay acceso a notificaciones) o teclas
/// multimedia de AudioManager como respaldo inmediato.
class AndroidMediaService implements MediaService {
  AndroidMediaService() {
    _startListening();
  }

  static const _methodChannel = MethodChannel('moto_dash_adventure/media');
  static const _eventChannel = EventChannel('moto_dash_adventure/media_events');

  static const _defaultTrack = MediaTrack(
    id: 'ANDROID-MEDIA',
    title: 'Sin reproducción activa',
    artist: 'Spotify · YouTube Music · Sistema',
    duration: Duration.zero,
  );

  final _trackController = StreamController<MediaTrack>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _snapshotController =
      StreamController<ExternalMediaSnapshot>.broadcast();
  StreamSubscription<dynamic>? _eventSubscription;

  ExternalMediaSnapshot _latest = const ExternalMediaSnapshot(
    track: _defaultTrack,
    position: Duration.zero,
    playing: false,
    connected: true,
    hasNotificationAccess: false,
  );

  ExternalMediaSnapshot get latestSnapshot => _latest;

  Stream<ExternalMediaSnapshot> get snapshotStream =>
      _snapshotController.stream;

  void _startListening() {
    try {
      _eventSubscription = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is Map) {
            _handleEvent(Map<String, dynamic>.from(event));
          }
        },
        onError: (_) {
          // Evitar fallos no capturados en pruebas o entornos sin canal.
        },
      );
      refreshState();
    } on MissingPluginException {
      // Entorno de pruebas sin canal nativo.
    }
  }

  void _handleEvent(Map<String, dynamic> map) {
    final title = (map['title'] as String?)?.trim();
    final artist = (map['artist'] as String?)?.trim();
    final durationMs = (map['durationMs'] as num?)?.toInt() ?? 0;
    final positionMs = (map['positionMs'] as num?)?.toInt() ?? 0;
    final playing = map['playing'] as bool? ?? false;
    final hasAccess = map['hasNotificationAccess'] as bool? ?? false;
    final hasActiveSession = map['hasActiveSession'] as bool? ?? false;
    final sourceApp = (map['sourceApp'] as String?)?.trim();
    final hasSourceApp = sourceApp != null && sourceApp.isNotEmpty;

    final fallbackTitle = playing
        ? 'Reproduciendo audio'
        : (hasActiveSession
              ? 'Reproducción en pausa'
              : 'Sin reproducción activa');
    final fallbackArtist = hasSourceApp
        ? sourceApp
        : (hasAccess
              ? (hasActiveSession
                    ? 'Metadatos no disponibles'
                    : 'Spotify · YouTube Music · Sistema')
              : 'Activa el acceso a notificaciones');

    final track = MediaTrack(
      id: hasSourceApp ? sourceApp : 'ANDROID-MEDIA',
      title: (title != null && title.isNotEmpty) ? title : fallbackTitle,
      artist: (artist != null && artist.isNotEmpty) ? artist : fallbackArtist,
      duration: Duration(milliseconds: durationMs > 0 ? durationMs : 0),
    );
    final position = Duration(milliseconds: positionMs.clamp(0, 86400000));

    _latest = ExternalMediaSnapshot(
      track: track,
      position: position,
      playing: playing,
      connected: hasActiveSession,
      hasNotificationAccess: hasAccess,
      sourceApp: sourceApp,
    );

    _trackController.add(track);
    _positionController.add(position);
    _snapshotController.add(_latest);
  }

  Future<void> refreshState() async {
    try {
      final result = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getMediaState',
      );
      if (result != null) {
        _handleEvent(result);
      }
    } on MissingPluginException {
      // Ignorar en pruebas.
    } on PlatformException {
      // Ignorar errores transitorios.
    }
  }

  Future<bool> isNotificationAccessGranted() async {
    try {
      final granted = await _methodChannel.invokeMethod<bool>(
        'isNotificationAccessGranted',
      );
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> openNotificationListenerSettings() async {
    try {
      await _methodChannel.invokeMethod<void>(
        'openNotificationListenerSettings',
      );
    } on MissingPluginException {
      // Ignorar en pruebas.
    } on PlatformException {
      // Ignorar.
    }
  }

  @override
  Stream<MediaTrack> get currentTrackStream => _trackController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Future<ServiceState<MediaTrack>> play() async {
    try {
      await _methodChannel.invokeMethod<void>('play');
      await refreshState();
      return ServiceState(
        status: ServiceStatus.ready,
        data: _latest.track,
        message: 'Reproducción enviada al teléfono',
      );
    } on MissingPluginException {
      return ServiceState(
        status: ServiceStatus.unavailable,
        data: _latest.track,
        message: 'Canal multimedia nativo no disponible',
      );
    }
  }

  @override
  Future<void> pause() async {
    try {
      await _methodChannel.invokeMethod<void>('pause');
      await refreshState();
    } on MissingPluginException {
      // Ignorar.
    }
  }

  @override
  Future<void> next() async {
    try {
      await _methodChannel.invokeMethod<void>('next');
      await refreshState();
    } on MissingPluginException {
      // Ignorar.
    }
  }

  @override
  Future<void> previous() async {
    try {
      await _methodChannel.invokeMethod<void>('previous');
      await refreshState();
    } on MissingPluginException {
      // Ignorar.
    }
  }

  Future<void> dispose() async {
    await _eventSubscription?.cancel();
    await _trackController.close();
    await _positionController.close();
    await _snapshotController.close();
  }
}
