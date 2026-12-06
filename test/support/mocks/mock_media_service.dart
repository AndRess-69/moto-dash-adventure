import 'dart:async';

import 'package:moto_dash_adventure/domain/models/media_track.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/services/interfaces/media_service.dart';

/// MOCK: reproduce metadatos simulados en una lista de demostración.
/// Se usa en Web, escritorio y pruebas sin canal nativo Android.
class MockMediaService implements MediaService {
  MockMediaService();

  static const _playlist = <MediaTrack>[
    MediaTrack(
      id: 'MOCK-TRACK-1',
      title: 'Ruta del Viento',
      artist: 'Banda Cordillera',
      duration: Duration(minutes: 3, seconds: 24),
    ),
    MediaTrack(
      id: 'MOCK-TRACK-2',
      title: 'Highway Run',
      artist: 'Adventure Sessions',
      duration: Duration(minutes: 3),
    ),
    MediaTrack(
      id: 'MOCK-TRACK-3',
      title: 'Paso de la Línea',
      artist: 'Café & Ruta',
      duration: Duration(minutes: 4, seconds: 12),
    ),
  ];

  final _trackController = StreamController<MediaTrack>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  Timer? _timer;
  int _index = 0;
  Duration _position = Duration.zero;

  MediaTrack get _current => _playlist[_index];

  @override
  Stream<MediaTrack> get currentTrackStream => _trackController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Future<ServiceState<MediaTrack>> play() async {
    _trackController.add(_current);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_position >= _current.duration) {
        _position = Duration.zero;
        _index = (_index + 1) % _playlist.length;
        _trackController.add(_current);
      } else {
        _position += const Duration(seconds: 1);
      }
      _positionController.add(_position);
    });

    return ServiceState(
      status: ServiceStatus.ready,
      data: _current,
      message: 'MOCK multimedia (datos simulados)',
    );
  }

  @override
  Future<void> pause() async {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Future<void> next() async {
    _index = (_index + 1) % _playlist.length;
    _position = Duration.zero;
    _trackController.add(_current);
    _positionController.add(_position);
  }

  @override
  Future<void> previous() async {
    _index = (_index - 1 + _playlist.length) % _playlist.length;
    _position = Duration.zero;
    _trackController.add(_current);
    _positionController.add(_position);
  }
}
