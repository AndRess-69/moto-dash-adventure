import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/navigation_guide.dart';
import '../models/navigation_route.dart';
import '../models/route_progress.dart';

class RouteGeometry {
  const RouteGeometry._();

  static const double _metersPerLatitudeDegree = 111132.0;

  static final Distance _distance = const Distance();

  static double distanceMeters(LatLng from, LatLng to) =>
      _distance.as(LengthUnit.Meter, from, to);

  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final deltaLon = (to.longitude - from.longitude) * math.pi / 180;
    final y = math.sin(deltaLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(deltaLon);
    final degrees = math.atan2(y, x) * 180 / math.pi;
    return (degrees + 360) % 360;
  }

  static RouteProgress progress(ActiveNavigationRoute route, LatLng position) {
    final segments = _buildSegments(route.polyline);
    final totalDistanceM = segments.isEmpty
        ? (route.polyline.isEmpty
              ? 0.0
              : distanceMeters(route.polyline.first, route.polyline.last))
        : segments.last.startM + segments.last.lengthM;

    if (segments.isEmpty) {
      final point = route.polyline.isEmpty ? position : route.polyline.first;
      return RouteProgress(
        position: position,
        snappedPosition: point,
        segmentIndex: 0,
        segmentFraction: 0,
        distanceFromRouteM: distanceMeters(position, point),
        distanceAlongM: 0,
        remainingDistanceM: totalDistanceM,
        totalDistanceM: totalDistanceM,
        segmentBearingDeg: bearingDegrees(position, route.destination),
        nextStepIndex: route.steps.isEmpty ? 0 : route.steps.length - 1,
        distanceToNextStepM: totalDistanceM,
        nextManeuver: ManeuverType.straight,
        nextInstruction: route.steps.isEmpty
            ? 'Continúa hacia tu destino'
            : route.steps.last.instruction,
        nextRoadName: route.steps.isEmpty
            ? route.destinationLabel
            : route.steps.last.roadName,
        remainingPolyline: [point],
        completedPolyline: const [],
      );
    }

    final projection = _projectOntoSegments(segments, position);
    final remainingDistanceM = math.max(
      0.0,
      totalDistanceM - projection.alongM,
    );
    final split = _splitPolyline(route.polyline, projection);
    final stepProjections = route.steps
        .map((step) => _projectOntoSegments(segments, step.location).alongM)
        .toList(growable: false);

    var nextStepIndex = -1;
    for (var i = 0; i < route.steps.length; i++) {
      if (route.steps[i].type == 'depart') {
        continue;
      }
      if (stepProjections[i] > projection.alongM + 18) {
        nextStepIndex = i;
        break;
      }
    }
    if (nextStepIndex < 0) {
      final arriveIndex = route.steps.lastIndexWhere(
        (step) => step.type == 'arrive',
      );
      nextStepIndex = arriveIndex >= 0
          ? arriveIndex
          : (route.steps.isEmpty ? -1 : route.steps.length - 1);
    }

    final nextStep = nextStepIndex >= 0 && nextStepIndex < route.steps.length
        ? route.steps[nextStepIndex]
        : null;
    final distanceToDestinationM = distanceMeters(position, route.destination);
    final isArrived =
        remainingDistanceM < 40 &&
        distanceToDestinationM < 70 &&
        projection.distanceFromRouteM < 80;

    final distanceToNextStepM = nextStep == null
        ? remainingDistanceM
        : math.max(0.0, stepProjections[nextStepIndex] - projection.alongM);

    return RouteProgress(
      position: position,
      snappedPosition: projection.point,
      segmentIndex: projection.segmentIndex,
      segmentFraction: projection.fraction,
      distanceFromRouteM: projection.distanceFromRouteM,
      distanceAlongM: projection.alongM,
      remainingDistanceM: isArrived ? 0 : remainingDistanceM,
      totalDistanceM: totalDistanceM,
      segmentBearingDeg: projection.bearingDeg,
      nextStepIndex: nextStepIndex,
      distanceToNextStepM: isArrived ? 0 : distanceToNextStepM,
      nextManeuver: isArrived
          ? ManeuverType.arrive
          : (nextStep?.maneuver ?? ManeuverType.straight),
      nextInstruction: isArrived
          ? 'Has llegado a tu destino'
          : (nextStep?.instruction ?? 'Continúa hacia tu destino'),
      nextRoadName: isArrived
          ? route.destinationLabel
          : (nextStep?.roadName ?? route.destinationLabel),
      remainingPolyline: isArrived ? [route.destination] : split.remaining,
      completedPolyline: isArrived ? split.remaining : split.completed,
      isArrived: isArrived,
    );
  }

  static List<_RouteSegment> _buildSegments(List<LatLng> polyline) {
    final segments = <_RouteSegment>[];
    var cumulative = 0.0;
    for (var i = 0; i < polyline.length - 1; i++) {
      final a = polyline[i];
      final b = polyline[i + 1];
      final length = distanceMeters(a, b);
      if (length <= 0.1) {
        continue;
      }
      segments.add(
        _RouteSegment(
          a: a,
          b: b,
          startM: cumulative,
          lengthM: length,
          bearingDeg: bearingDegrees(a, b),
        ),
      );
      cumulative += length;
    }
    return segments;
  }

  static _Projection _projectOntoSegments(
    List<_RouteSegment> segments,
    LatLng position,
  ) {
    _Projection? best;
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final referenceLatitude = (segment.a.latitude + segment.b.latitude) / 2;
      final metersPerLongitudeDegree =
          111320.0 * math.cos(referenceLatitude * math.pi / 180).abs();
      final dx =
          (segment.b.longitude - segment.a.longitude) *
          metersPerLongitudeDegree;
      final dy =
          (segment.b.latitude - segment.a.latitude) * _metersPerLatitudeDegree;
      final px =
          (position.longitude - segment.a.longitude) * metersPerLongitudeDegree;
      final py =
          (position.latitude - segment.a.latitude) * _metersPerLatitudeDegree;
      final denominator = dx * dx + dy * dy;
      final fraction = denominator <= 0
          ? 0.0
          : ((px * dx + py * dy) / denominator).clamp(0.0, 1.0);
      final point = LatLng(
        segment.a.latitude +
            (segment.b.latitude - segment.a.latitude) * fraction,
        segment.a.longitude +
            (segment.b.longitude - segment.a.longitude) * fraction,
      );
      final offset = distanceMeters(position, point);
      if (best == null || offset < best.distanceFromRouteM) {
        best = _Projection(
          segmentIndex: i,
          fraction: fraction.toDouble(),
          point: point,
          distanceFromRouteM: offset,
          alongM: segment.startM + segment.lengthM * fraction,
          bearingDeg: segment.bearingDeg,
        );
      }
    }

    return best ??
        _Projection(
          segmentIndex: 0,
          fraction: 0,
          point: segments.first.a,
          distanceFromRouteM: distanceMeters(position, segments.first.a),
          alongM: 0,
          bearingDeg: segments.first.bearingDeg,
        );
  }

  static _PolylineSplit _splitPolyline(
    List<LatLng> polyline,
    _Projection projection,
  ) {
    final completed = <LatLng>[
      ...polyline.take(projection.segmentIndex + 1),
      projection.point,
    ];
    final remaining = <LatLng>[
      projection.point,
      ...polyline.skip(projection.segmentIndex + 1),
    ];
    if (remaining.isEmpty) {
      remaining.add(projection.point);
    }
    return _PolylineSplit(
      completed: _deduplicate(completed),
      remaining: _deduplicate(remaining),
    );
  }

  static List<LatLng> _deduplicate(List<LatLng> points) {
    final result = <LatLng>[];
    for (final point in points) {
      if (result.isEmpty ||
          result.last.latitude != point.latitude ||
          result.last.longitude != point.longitude) {
        result.add(point);
      }
    }
    return result;
  }
}

class _RouteSegment {
  const _RouteSegment({
    required this.a,
    required this.b,
    required this.startM,
    required this.lengthM,
    required this.bearingDeg,
  });

  final LatLng a;
  final LatLng b;
  final double startM;
  final double lengthM;
  final double bearingDeg;
}

class _Projection {
  const _Projection({
    required this.segmentIndex,
    required this.fraction,
    required this.point,
    required this.distanceFromRouteM,
    required this.alongM,
    required this.bearingDeg,
  });

  final int segmentIndex;
  final double fraction;
  final LatLng point;
  final double distanceFromRouteM;
  final double alongM;
  final double bearingDeg;
}

class _PolylineSplit {
  const _PolylineSplit({required this.completed, required this.remaining});

  final List<LatLng> completed;
  final List<LatLng> remaining;
}
