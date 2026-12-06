import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/core/platform/platform_provider.dart';
import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/gps_position.dart';
import 'package:moto_dash_adventure/domain/models/notification_item.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/providers/notification_providers.dart';
import 'package:moto_dash_adventure/presentation/providers/service_providers.dart';
import 'package:moto_dash_adventure/presentation/widgets/notifications_panel.dart';
import 'package:moto_dash_adventure/services/interfaces/gps_service.dart';

import 'support/mocks/mock_notification_service.dart';

class _FakeGpsService implements GpsService {
  final controller = StreamController<GpsPosition>.broadcast();

  @override
  Stream<GpsPosition> get positionStream => controller.stream;

  @override
  Future<ServiceState<GpsPosition>> start() async {
    return const ServiceState(
      status: ServiceStatus.ready,
      message: 'GPS activo',
    );
  }

  @override
  Future<void> stop() async {}

  Future<void> close() => controller.close();
}

class _SpyNotificationService extends MockNotificationService {
  final List<String> calls = [];

  @override
  Future<bool> markAsRead(String notificationId) async {
    calls.add('markAsRead');
    return true;
  }

  @override
  Future<bool> dismiss(String notificationId) async {
    calls.add('dismiss');
    return true;
  }

  @override
  Future<bool> openNotification(String notificationId) async {
    calls.add('openNotification');
    return true;
  }

  @override
  Future<bool> openApp(String appId) async {
    calls.add('openApp');
    return true;
  }

  @override
  Future<bool> reply(String notificationId, String message) async {
    calls.add('reply');
    return true;
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancelAll');
  }
}

RideTelemetry _telemetry(double speed) => RideTelemetry(
  speed: VehicleSpeed(value: speed),
  rpm: EngineRpm(
    value: TachometerZone.virtualRpmForSpeed(speed),
    max: TachometerZone.maxVirtualRpm,
  ),
  zone: TachometerZone.forSpeed(speed),
  distanceKm: 0,
  averageKmh: 0,
  maxKmh: speed,
  elapsed: Duration.zero,
);

LiveGpsSnapshot _snapshot({
  double speed = 0,
  double accuracy = 5,
  bool hasAccuracy = true,
  bool hasPosition = true,
  Duration? age = Duration.zero,
  ServiceStatus status = ServiceStatus.ready,
}) => LiveGpsSnapshot(
  telemetry: _telemetry(speed),
  status: status,
  statusMessage: 'GPS activo',
  currentLatLng: hasPosition ? const LatLng(4.8, -75.7) : null,
  accuracyMeters: hasAccuracy ? accuracy : null,
  lastPositionAge: age,
);

void main() {
  group('LiveGpsTelemetryTracker', () {
    test(
      'usa reloj monotónico y no confía en timestamps del dispositivo',
      () async {
        var now = Duration.zero;
        final gps = _FakeGpsService();
        final tracker = LiveGpsTelemetryTracker(gps, monotonicNow: () => now);
        addTearDown(() async {
          await tracker.dispose();
          await gps.close();
        });

        await tracker.start();
        now = const Duration(seconds: 10);
        gps.controller.add(
          GpsPosition(
            latitude: 4.8,
            longitude: -75.7,
            accuracy: 5,
            timestamp: DateTime(2099),
            speedMps: 0,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(tracker.currentSnapshot.lastPositionAge, Duration.zero);
        now = const Duration(seconds: 13);
        expect(
          tracker.currentSnapshot.lastPositionAge,
          const Duration(seconds: 3),
        );

        tracker.markInterrupted();
        expect(tracker.currentSnapshot.lastPositionAge, isNull);
        expect(tracker.currentSnapshot.status, ServiceStatus.unavailable);

        gps.controller.add(
          GpsPosition(
            latitude: 4.81,
            longitude: -75.71,
            accuracy: 5,
            timestamp: DateTime(2099),
            speedMps: 0,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(tracker.currentSnapshot.lastPositionAge, isNull);
        expect(tracker.currentSnapshot.status, ServiceStatus.unavailable);

        await tracker.restartAfterResume();
        gps.controller.add(
          GpsPosition(
            latitude: 4.82,
            longitude: -75.72,
            accuracy: 5,
            timestamp: DateTime(2099),
            speedMps: 0,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(tracker.currentSnapshot.lastPositionAge, Duration.zero);
        expect(tracker.currentSnapshot.status, ServiceStatus.ready);
      },
    );
  });

  group('NotificationSafetyController', () {
    test('falla cerrada sin edad, sin posición o sin precisión', () async {
      final source = StreamController<LiveGpsSnapshot>.broadcast();
      final controller = NotificationSafetyController(source.stream);
      addTearDown(() async {
        controller.dispose();
        await source.close();
      });

      source.add(_snapshot(age: null));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(controller.state.actionsAllowed, isFalse);

      source.add(_snapshot(hasAccuracy: false));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(controller.state.actionsAllowed, isFalse);

      source.add(_snapshot(hasPosition: false));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(controller.state.actionsAllowed, isFalse);

      source.add(_snapshot(age: const Duration(seconds: 3)));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(controller.state.actionsAllowed, isFalse);
    });
  });

  group('NotificationController', () {
    test(
      'revalida seguridad antes de ejecutar y no llama al servicio',
      () async {
        final service = _SpyNotificationService();
        var safety = const NotificationSafetyState(
          actionsAllowed: false,
          reason: 'Vehículo en movimiento',
        );
        final controller = NotificationController(
          service,
          safetyReader: () => safety,
        );

        expect(await controller.markAsRead('1'), isFalse);
        expect(await controller.dismiss('1'), isFalse);
        expect(await controller.openNotification('1'), isFalse);
        expect(await controller.openApp('com.example'), isFalse);
        expect(await controller.reply('1', 'Voy en camino.'), isFalse);
        await controller.cancelAll();
        expect(service.calls, isEmpty);

        safety = const NotificationSafetyState(
          actionsAllowed: true,
          reason: 'Moto detenida',
        );
        expect(await controller.reply('1', 'Voy en camino.'), isTrue);
        expect(service.calls, ['reply']);
      },
    );
  });

  testWidgets('cierra respuesta rápida al perder la seguridad', (tester) async {
    final source = StreamController<LiveGpsSnapshot>.broadcast();
    final safetyController = NotificationSafetyController(source.stream);
    final service = _SpyNotificationService();
    addTearDown(() async {
      await source.close();
    });
    source.add(_snapshot());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformProvider.overrideWithValue(AppPlatform.android),
          notificationServiceProvider.overrideWithValue(service),
          notificationAccessProvider.overrideWith((ref) async => true),
          notificationFeedProvider.overrideWith(
            (ref) => Stream.value([
              NotificationItem(
                id: '1',
                appId: 'whatsapp',
                appName: 'WhatsApp',
                contactName: 'María',
                preview: '¿Nos vemos?',
                receivedAt: DateTime(2026, 12, 6),
                canReply: true,
              ),
            ]),
          ),
          notificationSafetyProvider.overrideWith((ref) => safetyController),
        ],
        child: MaterialApp(
          theme: AdventureTheme.dark,
          home: const Scaffold(
            body: SizedBox(
              width: 420,
              height: 620,
              child: NotificationsPanel(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 4, milliseconds: 200));
    expect(find.byIcon(Icons.reply), findsOneWidget);

    await tester.tap(find.byIcon(Icons.reply));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Respuesta rápida'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    source.add(_snapshot(speed: 2.0));
    await tester.pump();
    expect(safetyController.state.actionsAllowed, isFalse);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Respuesta rápida'), findsNothing);
    expect(service.calls, isEmpty);
  });
}
