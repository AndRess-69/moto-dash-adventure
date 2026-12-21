import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/gear_estimate.dart';
import '../../domain/models/rpm_estimate.dart';
import '../../features/dash_v2/models/dash_data.dart';
import '../../features/dash_v2/theme/dash_palette.dart';
import 'dashboard_providers.dart';
import 'service_providers.dart';
import 'settings_providers.dart';
import 'trip_providers.dart';

final dashPaletteProvider = Provider<DashPalette>((ref) {
  final mode = ref.watch(
    appSettingsProvider.select((settings) => settings.dashThemeMode),
  );
  final now = ref.watch(clockProvider).asData?.value;
  return DashPalette.resolve(mode: mode, now: now);
});

final dashThemeModeProvider = Provider<DashThemeMode>(
  (ref) => ref.watch(
    appSettingsProvider.select((settings) => settings.dashThemeMode),
  ),
);

final dashIsNightProvider = Provider<bool>(
  (ref) => ref.watch(dashPaletteProvider).isNight,
);

final dashSelectedStatsProvider = Provider<List<DashStat>>(
  (ref) =>
      ref.watch(appSettingsProvider.select((settings) => settings.dashStats)),
);

final dashTachProfileProvider = Provider<DashTachProfile>((ref) {
  final profile = ref.watch(activeMotorcycleProfileProvider);
  final maxRpm = profile.tachometerMaxRpm.round();
  return DashTachProfile(
    maxRpm: maxRpm,
    redlineRpm: profile.redlineRpm.round().clamp(1, maxRpm),
    labelStepRpm: maxRpm <= 8000 ? 1000 : 2000,
  );
});

int? _gearNumber(GearEstimate estimate) {
  if (!estimate.hasSignal) return null;
  return switch (estimate.gear) {
    EstimatedGear.neutral || EstimatedGear.unknown => null,
    EstimatedGear.first => 1,
    EstimatedGear.second => 2,
    EstimatedGear.third => 3,
    EstimatedGear.fourth => 4,
    EstimatedGear.fifth => 5,
    EstimatedGear.sixth => 6,
  };
}

String _gearLabel(GearEstimate estimate) {
  if (!estimate.hasSignal) return 'EST';
  return switch (estimate.gear) {
    EstimatedGear.unknown => '--',
    EstimatedGear.neutral => 'N',
    EstimatedGear.first => '1',
    EstimatedGear.second => '2',
    EstimatedGear.third => '3',
    EstimatedGear.fourth => '4',
    EstimatedGear.fifth => '5',
    EstimatedGear.sixth => '6',
  };
}

final dashDataProvider = Provider<DashData>((ref) {
  final snapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
  final telemetry = ref.watch(rideTelemetryProvider).asData?.value;
  final profile = ref.watch(activeMotorcycleProfileProvider);
  final gear = ref.watch(gearEstimateProvider);
  final bluetooth = ref.watch(bluetoothSnapshotProvider);
  final battery = ref.watch(batteryLevelProvider).asData?.value;
  final now = ref.watch(clockProvider).asData?.value ?? DateTime.now();
  final trip = ref.watch(manualTripProvider);
  final gpsActive = ref.watch(gpsConnectedProvider);
  final speedKmh = gpsActive ? telemetry?.speed.kmh ?? 0.0 : 0.0;
  final gearNumber = gpsActive ? _gearNumber(gear) : null;
  final rpmConfig = profile.rpmConfiguration;
  final rpm = RpmEstimator.estimate(
    speedKmh: speedKmh,
    gear: gearNumber,
    gearRatios: rpmConfig?.gearRatios,
    primaryDriveRatio: rpmConfig?.primaryDriveRatio,
    finalDriveRatio: rpmConfig?.finalDriveRatio,
    wheelCircumferenceM: rpmConfig?.wheelCircumferenceM,
  );
  final average = trip.averageKmhAt(now);
  final elapsed = trip.elapsedAt(now);

  return DashData(
    speedKmh: speedKmh,
    gear: gearNumber,
    gearLabel: _gearLabel(gear),
    rpm: rpm.value,
    rpmAvailable: rpm.available,
    rpmEstimated: rpm.isEstimated,
    distanceKm: trip.distanceKm,
    avgSpeedKmh: average,
    maxSpeedKmh: trip.maxSpeedKmh,
    elapsed: elapsed,
    time: now,
    cruiseKmh: average > 0 ? average : null,
    gpsActive: gpsActive,
    gpsAccuracyM: snapshot?.accuracyMeters,
    bluetoothOn: bluetooth?.enabled ?? false,
    bluetoothAudioConnected: bluetooth?.audioConnected ?? false,
    batteryPercent: battery,
  );
});
