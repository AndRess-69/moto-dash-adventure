enum TripSessionStatus { idle, running, paused, finished }

/// Viaje manual: solo acumula distancia y tiempo mientras el usuario lo indica.
class TripSession {
  const TripSession({
    required this.status,
    required this.distanceKm,
    required this.maxSpeedKmh,
    required this.accumulated,
    this.startedAt,
    this.runningSince,
    this.finishedAt,
    this.updatedAt,
  });

  const TripSession.idle()
    : status = TripSessionStatus.idle,
      distanceKm = 0,
      maxSpeedKmh = 0,
      accumulated = Duration.zero,
      startedAt = null,
      runningSince = null,
      finishedAt = null,
      updatedAt = null;

  final TripSessionStatus status;
  final double distanceKm;
  final double maxSpeedKmh;
  final Duration accumulated;
  final DateTime? startedAt;
  final DateTime? runningSince;
  final DateTime? finishedAt;
  final DateTime? updatedAt;

  bool get hasTrip => status != TripSessionStatus.idle;
  bool get isRunning => status == TripSessionStatus.running;
  bool get isPaused => status == TripSessionStatus.paused;
  bool get isFinished => status == TripSessionStatus.finished;

  Duration elapsedAt(DateTime now) {
    if (status != TripSessionStatus.running || runningSince == null) {
      return accumulated;
    }
    final live = now.difference(runningSince!);
    return accumulated + (live.isNegative ? Duration.zero : live);
  }

  double averageKmhAt(DateTime now) {
    final seconds = elapsedAt(now).inMilliseconds / 1000.0;
    if (seconds <= 0) return 0;
    return distanceKm / (seconds / 3600.0);
  }

  TripSession copyWith({
    TripSessionStatus? status,
    double? distanceKm,
    double? maxSpeedKmh,
    Duration? accumulated,
    DateTime? startedAt,
    DateTime? runningSince,
    bool clearRunningSince = false,
    DateTime? finishedAt,
    bool clearFinishedAt = false,
    DateTime? updatedAt,
  }) => TripSession(
    status: status ?? this.status,
    distanceKm: distanceKm ?? this.distanceKm,
    maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
    accumulated: accumulated ?? this.accumulated,
    startedAt: startedAt ?? this.startedAt,
    runningSince: clearRunningSince
        ? null
        : (runningSince ?? this.runningSince),
    finishedAt: clearFinishedAt ? null : (finishedAt ?? this.finishedAt),
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'distanceKm': distanceKm,
    'maxSpeedKmh': maxSpeedKmh,
    'accumulatedMs': accumulated.inMilliseconds,
    'startedAt': startedAt?.toIso8601String(),
    'runningSince': runningSince?.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
  };

  static TripSession? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final statusName = raw['status'];
    TripSessionStatus? status;
    for (final value in TripSessionStatus.values) {
      if (value.name == statusName) {
        status = value;
        break;
      }
    }
    if (status == null) return null;
    final distance = (raw['distanceKm'] as num?)?.toDouble();
    final maxSpeed = (raw['maxSpeedKmh'] as num?)?.toDouble();
    final accumulatedMs = (raw['accumulatedMs'] as num?)?.toInt();
    if (distance == null ||
        !distance.isFinite ||
        distance < 0 ||
        maxSpeed == null ||
        !maxSpeed.isFinite ||
        maxSpeed < 0 ||
        accumulatedMs == null ||
        accumulatedMs < 0) {
      return null;
    }
    return TripSession(
      status: status,
      distanceKm: distance,
      maxSpeedKmh: maxSpeed,
      accumulated: Duration(milliseconds: accumulatedMs),
      startedAt: _parseDate(raw['startedAt']),
      runningSince: _parseDate(raw['runningSince']),
      finishedAt: _parseDate(raw['finishedAt']),
      updatedAt: _parseDate(raw['updatedAt']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }
}
