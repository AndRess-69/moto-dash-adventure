/// Umbrales GPS centralizados y documentados.
///
/// Cada consumidor usa la política de su propio caso de uso. La antigüedad se
/// calcula siempre con un reloj monotónico; un timestamp del sistema no se usa
/// como única fuente de validez.
abstract final class GpsPolicies {
  const GpsPolicies._();

  /// Antigüedad máxima de la última posición para seguridad, marcha,
  /// navegación y estado general del GPS.
  static const Duration freshPositionMaxAge = Duration(seconds: 2);

  /// Tras este tiempo la telemetría deja de presentarse como actual.
  static const Duration staleTelemetryMaxAge = Duration(seconds: 3);

  /// Frecuencia de comprobación de frescura de la seguridad de notificaciones.
  static const Duration freshnessCheckInterval = Duration(milliseconds: 300);

  /// Frecuencia de emisión de telemetría cuando no llegan posiciones.
  static const Duration telemetryEmitInterval = Duration(milliseconds: 500);

  /// Tiempo mínimo de parada sostenida antes de habilitar acciones.
  static const Duration notificationStopConfirmation = Duration(seconds: 4);

  /// Precisión máxima para acciones de notificaciones.
  static const double notificationMaxAccuracyMeters = 15;

  /// Velocidad máxima considerada detenido para acciones de notificaciones.
  static const double notificationStationaryMaxSpeedKmh = 1.5;

  /// Precisión máxima para estimar la marcha.
  static const double gearMaxAccuracyMeters = 25;

  /// Histéresis de cambio de marcha estimada.
  static const double gearHysteresisKmh = 3;

  /// Precisión máxima para calcular rutas y seguir indicaciones.
  static const double navigationMaxAccuracyMeters = 25;

  /// Ruido de GPS por debajo del cual la velocidad se considera cero.
  static const double stopNoiseMaxSpeedKmh = 1.5;

  /// Distancia mínima entre puntos aceptados para el rastro.
  static const double trailMinDistanceMeters = 2.5;

  /// Precisión máxima para aceptar puntos en el rastro.
  static const double trailMaxAccuracyMeters = 45;

  /// Límite de velocidad derivada por si el GPS no reporta velocidad.
  static const double maxDerivedSpeedKmh = 220;

  /// La antigüedad es válida solo si existe, no es negativa y está dentro del
  /// límite. Los valores por defecto fallan cerrados.
  static bool isFresh(Duration? age) {
    if (age == null || age.isNegative) return false;
    return age < freshPositionMaxAge;
  }

  /// Una precisión ausente o inválida nunca se considera aceptable.
  static bool hasAcceptableAccuracy(double? accuracyMeters, double maxMeters) {
    if (accuracyMeters == null || !accuracyMeters.isFinite) return false;
    return accuracyMeters >= 0 && accuracyMeters <= maxMeters;
  }
}
