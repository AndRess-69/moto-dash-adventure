import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/widgets/bottom_stats_bar.dart';
import 'package:moto_dash_adventure/presentation/widgets/instrument_cluster.dart';
import 'package:moto_dash_adventure/presentation/widgets/multimedia_panel.dart';
import 'package:moto_dash_adventure/presentation/widgets/top_status_bar.dart';

void main() {
  const telemetry = RideTelemetry(
    speed: VehicleSpeed(value: 72),
    rpm: EngineRpm(value: 8727, max: TachometerZone.maxVirtualRpm),
    zone: TachometerZone.normal,
    distanceKm: 3.42,
    averageKmh: 61,
    maxKmh: 98,
    elapsed: Duration(minutes: 12, seconds: 34),
  );

  Widget wrap(Widget child, {required double width, required double height}) {
    return ProviderScope(
      overrides: [
        rideTelemetryProvider.overrideWith((ref) => Stream.value(telemetry)),
        clockProvider.overrideWith(
          (ref) => Stream.value(DateTime(2026, 12, 4, 18, 42)),
        ),
      ],
      child: MaterialApp(
        theme: AdventureTheme.dark,
        home: Scaffold(
          body: Center(
            child: SizedBox(width: width, height: height, child: child),
          ),
        ),
      ),
    );
  }

  testWidgets('TopStatusBar no desborda a 1024px', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 576));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrap(const TopStatusBar(), width: 1004, height: 60),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('InstrumentCluster no desborda a 720p', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrap(const InstrumentCluster(), width: 470, height: 500),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('MultimediaPanel compacto no desborda a 720p', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrap(const MultimediaPanel(), width: 340, height: 500),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('BottomStatsBar no desborda a 1024px', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 576));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrap(
        BottomStatsBar(
          pageIndex: 0,
          pageCount: 3,
          pageLabel: 'DASH',
          onPrevious: () {},
          onNext: () {},
        ),
        width: 1004,
        height: 74,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  group('ventana mínima 16:9 (800x450)', () {
    testWidgets('TopStatusBar no desborda', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 450));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        wrap(const TopStatusBar(), width: 780, height: 60),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('InstrumentCluster no desborda', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 450));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        wrap(const InstrumentCluster(), width: 296, height: 300),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('MultimediaPanel compacto no desborda', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 450));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        wrap(const MultimediaPanel(), width: 218, height: 300),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('BottomStatsBar no desborda', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 450));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        wrap(
          BottomStatsBar(
            pageIndex: 2,
            pageCount: 3,
            pageLabel: 'MEDIA',
            onPrevious: () {},
            onNext: () {},
          ),
          width: 780,
          height: 74,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
