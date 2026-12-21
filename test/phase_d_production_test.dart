import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moto_dash_adventure/data/device/android_device_bridge.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/media_track.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/providers/media_player_provider.dart';
import 'package:moto_dash_adventure/presentation/providers/settings_providers.dart';
import 'package:moto_dash_adventure/services/interfaces/media_service.dart';

class _RecordingMediaService implements MediaService {
  final calls = <String>[];

  @override
  Stream<MediaTrack> get currentTrackStream => const Stream.empty();

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Future<ServiceState<MediaTrack>> play() async {
    calls.add('play');
    return const ServiceState(
      status: ServiceStatus.ready,
      data: MediaTrack(
        id: 'test',
        title: 'Prueba',
        artist: 'Test',
        duration: Duration(minutes: 3),
      ),
    );
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> next() async => calls.add('next');

  @override
  Future<void> previous() async => calls.add('previous');
}

LiveGpsSnapshot _snapshot({
  LatLng? position = const LatLng(4.8, -75.7),
  Duration? age = Duration.zero,
  double accuracy = 5,
  double speed = 42,
}) => LiveGpsSnapshot(
  telemetry: RideTelemetry(
    speed: VehicleSpeed(value: speed),
    rpm: EngineRpm(
      value: TachometerZone.virtualRpmForSpeed(speed),
      max: TachometerZone.maxVirtualRpm,
    ),
    zone: TachometerZone.forSpeed(speed),
    distanceKm: 0,
    averageKmh: speed,
    maxKmh: speed,
    elapsed: Duration.zero,
  ),
  status: ServiceStatus.ready,
  statusMessage: 'GPS activo',
  currentLatLng: position,
  accuracyMeters: accuracy,
  lastPositionAge: age,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('solo abre enlaces HTTPS de atribución permitidos', () {
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl(
        'https://www.openstreetmap.org/copyright',
      ),
      isTrue,
    );
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl(
        'https://openfreemap.org/attributions',
      ),
      isTrue,
    );
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl('http://openfreemap.org/x'),
      isFalse,
    );
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl('https://carto.com/x'),
      isFalse,
    );
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl('https://evil.example/x'),
      isFalse,
    );
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl(
        'https://openstreetmap.org.evil.example/x',
      ),
      isFalse,
    );
    expect(
      AndroidDeviceBridge.isAllowedExternalUrl('javascript:alert(1)'),
      isFalse,
    );
  });

  test('el mapa no usa (0, 0) como posición cuando falta el GPS', () async {
    final container = ProviderContainer(
      overrides: [
        liveGpsSnapshotProvider.overrideWith(
          (ref) => Stream.value(_snapshot(position: null)),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(liveGpsSnapshotProvider.future);

    expect(container.read(activeMapPositionProvider), isNull);
    expect(
      kNeutralMapCenter.latitude == 0 && kNeutralMapCenter.longitude == 0,
      isFalse,
    );
  });

  test('batteryLevelProvider refresca el nivel periódicamente', () async {
    var reads = 0;
    final container = ProviderContainer(
      overrides: [
        batteryLevelReaderProvider.overrideWithValue(() async => ++reads),
        batteryRefreshIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 20),
        ),
      ],
    );
    addTearDown(container.dispose);
    final levels = <int>[];
    final subscription = container.listen<AsyncValue<int?>>(
      batteryLevelProvider,
      (_, next) {
        final level = next.asData?.value;
        if (level != null) levels.add(level);
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(levels, isNotEmpty);
    expect(levels.first, 1);
    expect(levels.length, greaterThanOrEqualTo(2));
  });

  test('los ajustes persisten y la marcha respeta el interruptor', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        liveGpsSnapshotProvider.overrideWith(
          (ref) => Stream.value(_snapshot()),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(liveGpsSnapshotProvider.future);
    final settings = container.read(appSettingsProvider.notifier);

    await settings.setUiScale(1.15);
    await settings.setInitialZoom(11);
    await settings.setFollowGps(false);
    await settings.setShowGearEstimate(false);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('ui_scale'), 1.15);
    expect(prefs.getDouble('initial_zoom'), 11);
    expect(prefs.getBool('follow_gps'), isFalse);
    expect(prefs.getBool('show_gear_estimate'), isFalse);
    expect(container.read(gearEstimateProvider).hasSignal, isFalse);

    await settings.setShowGearEstimate(true);
    expect(container.read(gearEstimateProvider).hasSignal, isTrue);
  });

  test('el control multimedia delega siguiente, anterior y pausa', () async {
    final service = _RecordingMediaService();
    final controller = MediaPlayerController(service);
    addTearDown(controller.dispose);

    await controller.next();
    await controller.previous();
    await controller.togglePlay();
    expect(controller.state.playing, isTrue);
    await controller.togglePlay();

    expect(service.calls, ['next', 'previous', 'play', 'pause']);
    expect(controller.state.playing, isFalse);
  });
}
