import 'package:flutter/material.dart';

/// Las 4 estadísticas posibles; el usuario muestra 3.
enum DashStat { distance, average, max, time }

extension DashStatX on DashStat {
  String get label => switch (this) {
    DashStat.distance => 'DISTANCIA',
    DashStat.average => 'PROMEDIO',
    DashStat.max => 'MÁXIMA',
    DashStat.time => 'TIEMPO',
  };

  IconData get icon => switch (this) {
    DashStat.distance => Icons.route,
    DashStat.average => Icons.speed,
    DashStat.max => Icons.terrain,
    DashStat.time => Icons.timer_outlined,
  };

  /// Devuelve (valor, unidad).
  (String, String) format(DashData d) => switch (this) {
    DashStat.distance => (d.distanceKm.toStringAsFixed(1), ' km'),
    DashStat.average => (d.avgSpeedKmh.round().toString(), ' km/h'),
    DashStat.max => (d.maxSpeedKmh.round().toString(), ' km/h'),
    DashStat.time => (_fmtDuration(d.elapsed), ''),
  };
}

String _fmtDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

/// Perfil del tacómetro. Debe construirse desde el perfil de moto existente.
@immutable
class DashTachProfile {
  const DashTachProfile({
    this.maxRpm = 12000,
    this.redlineRpm = 10000,
    this.labelStepRpm = 2000,
    this.segmentsPerThousand = 1.6,
  }) : assert(maxRpm > 0),
       assert(redlineRpm <= maxRpm),
       assert(labelStepRpm > 0);

  final int maxRpm;
  final int redlineRpm;
  final int labelStepRpm;
  final double segmentsPerThousand;

  @override
  bool operator ==(Object other) =>
      other is DashTachProfile &&
      other.maxRpm == maxRpm &&
      other.redlineRpm == redlineRpm &&
      other.labelStepRpm == labelStepRpm &&
      other.segmentsPerThousand == segmentsPerThousand;

  @override
  int get hashCode =>
      Object.hash(maxRpm, redlineRpm, labelStepRpm, segmentsPerThousand);
}

/// Datos que consume la UI. Un adaptador los llena desde los servicios reales.
@immutable
class DashData {
  const DashData({
    required this.speedKmh,
    required this.gear,
    required this.rpm,
    required this.distanceKm,
    required this.avgSpeedKmh,
    required this.maxSpeedKmh,
    required this.elapsed,
    required this.time,
    this.cruiseKmh,
    this.gpsActive = false,
    this.gpsAccuracyM,
    this.rpmAvailable = false,
    this.rpmEstimated = false,
    this.bluetoothOn = false,
    this.bluetoothAudioConnected = false,
    this.batteryPercent,
    this.dotsLeftTotal = 5,
    this.dotsLeftActive = 0,
    this.dotsRightTotal = 4,
    this.dotsRightActive = 0,
    this.gearLabel = 'EST',
  });

  final double speedKmh;

  /// null o 0 se muestra como "N".
  final int? gear;
  final double rpm;
  final double distanceKm;
  final double avgSpeedKmh;
  final double maxSpeedKmh;
  final Duration elapsed;
  final DateTime time;
  final double? cruiseKmh;
  final bool gpsActive;
  final double? gpsAccuracyM;

  /// Solo es true si existe una estimación física válida o una lectura OBD.
  final bool rpmAvailable;

  /// Diferencia una estimación calculada de una lectura real de motor.
  final bool rpmEstimated;
  final bool bluetoothOn;
  final bool bluetoothAudioConnected;
  final int? batteryPercent;
  final int dotsLeftTotal, dotsLeftActive, dotsRightTotal, dotsRightActive;
  final String gearLabel;
}
