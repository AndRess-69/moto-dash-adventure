import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/data/device/osm_routing_service.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/gear_estimate.dart';
import 'package:moto_dash_adventure/domain/models/media_track.dart';
import 'package:moto_dash_adventure/domain/models/navigation_guide.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/providers/media_player_provider.dart';
import 'package:moto_dash_adventure/presentation/screens/dashboard_screen.dart';
import 'package:moto_dash_adventure/presentation/widgets/tft_tachometer.dart';
import 'package:moto_dash_adventure/services/interfaces/media_service.dart';

class _TestRouteController extends ActiveRouteController {
  _TestRouteController(Ref ref) : super(ref, OsmRoutingService());

  void setRoute(ActiveNavigationRoute route) {
    state = ActiveRouteState(route: route);
  }
}

class _FakeMediaService implements MediaService {
  @override
  Stream<MediaTrack> get currentTrackStream => const Stream.empty();

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Future<ServiceState<MediaTrack>> play() async =>
      const ServiceState(status: ServiceStatus.ready);

  @override
  Future<void> pause() async {}

  @override
  Future<void> next() async {}

  @override
  Future<void> previous() async {}
}

class _TestMediaController extends MediaPlayerController {
  _TestMediaController(Ref ref) : super(_FakeMediaService());

  void setPlaying() {
    state = const MediaPlayerState(
      track: MediaTrack(
        id: 'test',
        title: 'Ruta 66',
        artist: 'Prueba',
        duration: Duration(minutes: 3),
      ),
      position: Duration(seconds: 45),
      playing: true,
      connected: true,
      isExternalControl: true,
      hasNotificationAccess: true,
      sourceApp: 'Spotify',
    );
  }
}

const _telemetry = RideTelemetry(
  speed: VehicleSpeed(value: 48),
  rpm: EngineRpm(value: 5818, max: 12000),
  zone: TachometerZone.normal,
  distanceKm: 12.4,
  averageKmh: 41,
  maxKmh: 48,
  elapsed: Duration(minutes: 18, seconds: 7),
);

Widget _app({
  bool gpsConnected = true,
  ActiveNavigationRoute? route,
  bool playingMedia = false,
}) {
  return ProviderScope(
    overrides: [
      rideTelemetryProvider.overrideWith((ref) => Stream.value(_telemetry)),
      gpsConnectedProvider.overrideWithValue(gpsConnected),
      gearEstimateProvider.overrideWithValue(
        const GearEstimate(
          gear: EstimatedGear.second,
          hasSignal: true,
          speedKmh: 48,
        ),
      ),
      clockProvider.overrideWith(
        (ref) => Stream.value(DateTime(2026, 12, 6, 9, 15)),
      ),
      batteryLevelProvider.overrideWith((ref) => Stream<int?>.value(76)),
      if (playingMedia)
        mediaPlayerProvider.overrideWith(
          (ref) => _TestMediaController(ref)..setPlaying(),
        ),
      if (route != null) ...[
        activeRouteProvider.overrideWith(
          (ref) => _TestRouteController(ref)..setRoute(route),
        ),
        navigationGuideProvider.overrideWithValue(
          const NavigationGuide(
            instruction: 'Gira a la derecha en Calle 10',
            roadName: 'Calle 10',
            distanceToManeuverM: 320,
            remainingKm: 6.4,
            maneuver: ManeuverType.right,
          ),
        ),
      ],
    ],
    child: MaterialApp(
      theme: AdventureTheme.dark,
      home: const DashboardScreen(),
    ),
  );
}

Future<void> _pumpDashboard(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_app());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 420));
}

void main() {
  for (final size in const [
    Size(700, 360),
    Size(720, 400),
    Size(800, 360),
    Size(800, 400),
    Size(960, 400),
    Size(960, 441),
    Size(1024, 540),
    Size(1280, 540),
  ]) {
    testWidgets(
      'DASH prioriza velocidad y marcha a ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await _pumpDashboard(tester, size);

        expect(find.byType(TftTachometer), findsOneWidget);
        final speedFinder = find.byKey(const Key('dash-speed-value'));
        final gearFinder = find.byKey(const Key('dash-gear-value'));
        expect(speedFinder, findsOneWidget);
        expect(gearFinder, findsOneWidget);

        final speed = tester.widget<Text>(speedFinder);
        final gear = tester.widget<Text>(gearFinder);
        expect(speed.data, '48');
        expect(gear.data, '~2ª');
        expect(speed.style?.fontSize, greaterThan(70));
        expect(gear.style?.fontSize, greaterThan(36));
        expect(find.text('EST'), findsOneWidget);
        expect(find.byKey(const Key('dash-rpm-value')), findsOneWidget);

        final dial = tester.getRect(find.byType(TftTachometer));
        expect(dial.left, greaterThanOrEqualTo(0));
        expect(dial.top, greaterThanOrEqualTo(0));
        expect(dial.right, lessThanOrEqualTo(size.width));
        expect(dial.bottom, lessThanOrEqualTo(size.height));
        expect(dial.width, greaterThan(size.width * 0.60));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('DASH sin GPS no inventa velocidad ni marcha', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(960, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(gpsConnected: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));

    final speed = tester.widget<Text>(
      find.byKey(const Key('dash-speed-value')),
    );
    final gear = tester.widget<Text>(find.byKey(const Key('dash-gear-value')));
    expect(speed.data, '—');
    expect(gear.data, '—');
    expect(find.text('SIN GPS'), findsWidgets);
    expect(find.byType(TftTachometer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DASH muestra navegación compacta solo con ruta activa', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(960, 441));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _app(
        route: ActiveNavigationRoute(
          destination: const LatLng(4.82, -75.70),
          destinationLabel: 'Taller Central',
          polyline: const [LatLng(4.81, -75.70), LatLng(4.82, -75.70)],
          steps: const [],
          totalDistanceKm: 6.4,
          estimatedDuration: Duration(minutes: 15),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));

    expect(find.text('NAVEGACIÓN'), findsOneWidget);
    expect(find.text('320 m'), findsOneWidget);
    expect(find.textContaining('Taller Central'), findsWidgets);
    expect(find.byIcon(Icons.turn_right), findsOneWidget);
    expect(find.byKey(const Key('dash-speed-value')), findsOneWidget);
    expect(find.byKey(const Key('dash-gear-value')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DASH muestra música compacta solo con reproducción real', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(960, 441));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(playingMedia: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));

    expect(find.text('Ruta 66'), findsOneWidget);
    expect(find.text('Prueba'), findsOneWidget);
    expect(find.text('SPOTIFY'), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(find.byKey(const Key('dash-speed-value')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DASH sin ruta no muestra tarjeta de navegación', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _pumpDashboard(tester, const Size(960, 441));

    expect(find.text('NAVEGACIÓN'), findsNothing);
    expect(find.byIcon(Icons.turn_right), findsNothing);
    expect(find.text('Ruta 66'), findsNothing);
    expect(find.byIcon(Icons.pause), findsNothing);
    expect(find.byKey(const Key('dash-speed-value')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in const [0.85, 1.15]) {
    testWidgets('DASH conserva jerarquía con escala de texto $scale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'ui_scale': scale});
      await _pumpDashboard(tester, const Size(800, 360));

      expect(find.byKey(const Key('dash-speed-value')), findsOneWidget);
      expect(find.byKey(const Key('dash-gear-value')), findsOneWidget);
      expect(find.byKey(const Key('dash-rpm-value')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
