import 'gear_estimate.dart';
import 'tachometer_zone.dart';

class RpmConfiguration {
  const RpmConfiguration({
    required this.gearRatios,
    required this.primaryDriveRatio,
    required this.finalDriveRatio,
    required this.wheelCircumferenceM,
  });

  /// Relaciones de 1ª a 6ª marcha.
  final List<double> gearRatios;
  final double primaryDriveRatio;
  final double finalDriveRatio;
  final double wheelCircumferenceM;

  bool get isValid {
    if (gearRatios.length != 6 ||
        !primaryDriveRatio.isFinite ||
        primaryDriveRatio <= 0 ||
        !finalDriveRatio.isFinite ||
        finalDriveRatio <= 0 ||
        !wheelCircumferenceM.isFinite ||
        wheelCircumferenceM <= 0) {
      return false;
    }
    return gearRatios.every((ratio) => ratio.isFinite && ratio > 0);
  }

  Map<String, Object> toJson() => {
    'gearRatios': gearRatios,
    'primaryDriveRatio': primaryDriveRatio,
    'finalDriveRatio': finalDriveRatio,
    'wheelCircumferenceM': wheelCircumferenceM,
  };

  static RpmConfiguration? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final ratios = value['gearRatios'];
    final primary = value['primaryDriveRatio'];
    final finalDrive = value['finalDriveRatio'];
    final wheel = value['wheelCircumferenceM'];
    if (ratios is! List ||
        primary is! num ||
        finalDrive is! num ||
        wheel is! num) {
      return null;
    }
    final parsedRatios = <double>[];
    for (final ratio in ratios) {
      if (ratio is! num || !ratio.isFinite) return null;
      parsedRatios.add(ratio.toDouble());
    }
    final config = RpmConfiguration(
      gearRatios: List<double>.unmodifiable(parsedRatios),
      primaryDriveRatio: primary.toDouble(),
      finalDriveRatio: finalDrive.toDouble(),
      wheelCircumferenceM: wheel.toDouble(),
    );
    return config.isValid ? config : null;
  }
}

/// Perfil editable y genérico de la motocicleta.
///
/// No contiene datos mecánicos medidos ni detectados: los valores son
/// estimaciones de referencia que el usuario debe ajustar a su moto.
class MotorcycleProfile {
  const MotorcycleProfile({
    required this.id,
    required this.name,
    required this.gearBoundariesKmh,
    required this.tachometerMaxRpm,
    required this.redlineRpm,
    this.rpmConfiguration,
  });

  static const defaultId = 'standard';
  static const defaultName = 'Estándar (editable)';

  static const defaultProfile = MotorcycleProfile(
    id: defaultId,
    name: defaultName,
    gearBoundariesKmh: GearEstimator.defaultBoundariesKmh,
    tachometerMaxRpm: TachometerZone.maxVirtualRpm,
    redlineRpm: TachometerZone.defaultRedlineRpm,
  );

  final String id;
  final String name;

  /// Límites superiores de N, 1ª, 2ª, 3ª, 4ª y 5ª.
  ///
  /// La 6ª marcha queda por encima del último límite. La lista siempre tiene
  /// seis elementos ordenados de menor a mayor.
  final List<double> gearBoundariesKmh;
  final double tachometerMaxRpm;
  final double redlineRpm;

  /// Datos mecánicos opcionales. Sin ellos el DASH muestra RPM no disponible.
  final RpmConfiguration? rpmConfiguration;

  bool get isValid {
    if (rpmConfiguration != null && !rpmConfiguration!.isValid) return false;
    if (gearBoundariesKmh.length != 6 ||
        !tachometerMaxRpm.isFinite ||
        tachometerMaxRpm <= 0 ||
        !redlineRpm.isFinite ||
        redlineRpm <= 0 ||
        redlineRpm > tachometerMaxRpm) {
      return false;
    }
    for (var i = 0; i < gearBoundariesKmh.length; i++) {
      final boundary = gearBoundariesKmh[i];
      if (!boundary.isFinite || boundary <= 0) return false;
      if (i > 0 && boundary <= gearBoundariesKmh[i - 1]) return false;
    }
    return true;
  }

  static const _unset = Object();

  MotorcycleProfile copyWith({
    String? id,
    String? name,
    List<double>? gearBoundariesKmh,
    double? tachometerMaxRpm,
    double? redlineRpm,
    Object? rpmConfiguration = _unset,
  }) => MotorcycleProfile(
    id: id ?? this.id,
    name: name ?? this.name,
    gearBoundariesKmh: gearBoundariesKmh ?? this.gearBoundariesKmh,
    tachometerMaxRpm: tachometerMaxRpm ?? this.tachometerMaxRpm,
    redlineRpm: redlineRpm ?? this.redlineRpm,
    rpmConfiguration: identical(rpmConfiguration, _unset)
        ? this.rpmConfiguration
        : rpmConfiguration as RpmConfiguration?,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'gearBoundariesKmh': gearBoundariesKmh,
    'tachometerMaxRpm': tachometerMaxRpm,
    'redlineRpm': redlineRpm,
    if (rpmConfiguration != null)
      'rpmConfiguration': rpmConfiguration!.toJson(),
  };

  static MotorcycleProfile? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final name = value['name'];
    final boundaries = value['gearBoundariesKmh'];
    final maxRpm = value['tachometerMaxRpm'];
    final redline = value['redlineRpm'];
    if (id is! String ||
        id.isEmpty ||
        name is! String ||
        name.isEmpty ||
        boundaries is! List ||
        maxRpm is! num ||
        redline is! num) {
      return null;
    }

    final parsed = <double>[];
    for (final boundary in boundaries) {
      if (boundary is! num || !boundary.isFinite) return null;
      parsed.add(boundary.toDouble());
    }
    if (parsed.length != 6) return null;
    for (var i = 0; i < parsed.length; i++) {
      if (parsed[i] <= 0) return null;
      if (i > 0 && parsed[i] <= parsed[i - 1]) return null;
    }

    final max = maxRpm.toDouble();
    final red = redline.toDouble();
    if (!max.isFinite || !red.isFinite || max <= 0 || red <= 0 || red > max) {
      return null;
    }

    return MotorcycleProfile(
      id: id,
      name: name,
      gearBoundariesKmh: List<double>.unmodifiable(parsed),
      tachometerMaxRpm: max,
      redlineRpm: red,
      rpmConfiguration: RpmConfiguration.tryFromJson(value['rpmConfiguration']),
    );
  }
}
