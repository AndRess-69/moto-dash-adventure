import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../domain/models/navigation_guide.dart';

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.name,
    required this.subtitle,
    required this.location,
  });

  final String name;
  final String subtitle;
  final LatLng location;
}

class RouteStep {
  const RouteStep({
    required this.maneuver,
    required this.instruction,
    required this.roadName,
    required this.location,
    required this.distanceMeters,
  });

  final ManeuverType maneuver;
  final String instruction;
  final String roadName;
  final LatLng location;
  final double distanceMeters;
}

class ActiveNavigationRoute {
  const ActiveNavigationRoute({
    required this.destination,
    required this.destinationLabel,
    required this.polyline,
    required this.steps,
    required this.totalDistanceKm,
    required this.estimatedDuration,
  });

  final LatLng destination;
  final String destinationLabel;
  final List<LatLng> polyline;
  final List<RouteStep> steps;
  final double totalDistanceKm;
  final Duration estimatedDuration;
}

/// Servicio de búsqueda de destinos (Nominatim OSM) y cálculo de rutas
/// giro a giro por carretera (OSRM) sin claves privadas.
class OsmRoutingService {
  OsmRoutingService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  void dispose() => _client.close();
  static const _distanceCalc = Distance();
  static DateTime? _lastNominatimRequest;
  static final Map<String, List<PlaceSearchResult>> _searchCache = {};
  // Antes de publicar, completar el User-Agent con un canal de contacto mantenido.
  static const _headers = <String, String>{
    'User-Agent': 'MotoDashAdventure/0.1 (Android motorcycle dashboard)',
    'Accept-Language': 'es',
  };

  /// Limpia el estado estático compartido entre pruebas de búsqueda.
  static void resetSearchStateForTest() {
    _lastNominatimRequest = null;
    _searchCache.clear();
  }

  Future<List<PlaceSearchResult>> searchDestination(
    String query, {
    LatLng? near,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final cacheKey =
        '${trimmed.toLowerCase()}|${near?.latitude.toStringAsFixed(2)}|${near?.longitude.toStringAsFixed(2)}';
    final cached = _searchCache[cacheKey];
    if (cached != null) return cached;
    final last = _lastNominatimRequest;
    if (last != null) {
      final wait = const Duration(seconds: 1) - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
    }
    _lastNominatimRequest = DateTime.now();

    final params = <String, String>{
      'q': trimmed,
      'format': 'jsonv2',
      'limit': '6',
      'addressdetails': '1',
    };
    if (near != null) {
      final dLon = 0.8;
      final dLat = 0.8;
      params['viewbox'] =
          '${near.longitude - dLon},${near.latitude + dLat},${near.longitude + dLon},${near.latitude - dLat}';
      params['bounded'] = '1';
    }

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', params);
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw Exception('Error buscando destino (${response.statusCode})');
    }

    final list = jsonDecode(response.body) as List<dynamic>;
    final parsed = list
        .map((item) {
          final map = item as Map<String, dynamic>;
          final lat = double.tryParse('${map['lat']}');
          final lon = double.tryParse('${map['lon']}');
          if (lat == null || lon == null) return null;

          final displayName = (map['display_name'] as String? ?? '').trim();
          final parts = displayName.split(',').map((e) => e.trim()).toList();
          final primary = (map['name'] as String?)?.trim();
          final title = (primary != null && primary.isNotEmpty)
              ? primary
              : (parts.isNotEmpty ? parts.first : trimmed);
          final subtitle = parts.length > 1
              ? parts.skip(1).take(3).join(', ')
              : displayName;

          return PlaceSearchResult(
            name: title,
            subtitle: subtitle,
            location: LatLng(lat, lon),
          );
        })
        .whereType<PlaceSearchResult>()
        .toList();
    _searchCache[cacheKey] = List.unmodifiable(parsed);
    return parsed;
  }

  // El servidor público OSRM usa perfil 'driving'; no representa una ruta
  // específica para motocicletas. No cambiar hasta decidir proveedor/perfil.
  Future<ActiveNavigationRoute> fetchRoute(
    LatLng origin,
    LatLng destination, {
    required String destinationLabel,
  }) async {
    final path =
        '/route/v1/driving/${origin.longitude},${origin.latitude};${destination.longitude},${destination.latitude}';
    final uri = Uri.https('router.project-osrm.org', path, {
      'overview': 'full',
      'geometries': 'geojson',
      'steps': 'true',
    });

    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('Error calculando ruta (${response.statusCode})');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = json['routes'] as List<dynamic>?;
    if (routes == null || routes.isEmpty) {
      throw Exception('No se encontró ruta por carretera');
    }

    final route = routes.first as Map<String, dynamic>;
    final geometry = route['geometry'] as Map<String, dynamic>;
    final coords = geometry['coordinates'] as List<dynamic>;
    final polyline = coords.map((pair) {
      final p = pair as List<dynamic>;
      return LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble());
    }).toList();

    final steps = <RouteStep>[];
    final legs = route['legs'] as List<dynamic>? ?? const [];
    for (final leg in legs) {
      final legMap = leg as Map<String, dynamic>;
      final rawSteps = legMap['steps'] as List<dynamic>? ?? const [];
      for (final rawStep in rawSteps) {
        final stepMap = rawStep as Map<String, dynamic>;
        final maneuverMap =
            stepMap['maneuver'] as Map<String, dynamic>? ?? const {};
        final loc = maneuverMap['location'] as List<dynamic>?;
        if (loc == null || loc.length < 2) continue;

        final type = (maneuverMap['type'] as String? ?? 'turn').toLowerCase();
        final modifier = (maneuverMap['modifier'] as String? ?? '')
            .toLowerCase();
        final road = (stepMap['name'] as String? ?? '').trim();
        final distance = (stepMap['distance'] as num?)?.toDouble() ?? 0.0;

        steps.add(
          RouteStep(
            maneuver: _mapManeuver(type, modifier),
            instruction: _spanishInstruction(type, modifier, road),
            roadName: road.isNotEmpty ? road : destinationLabel,
            location: LatLng(
              (loc[1] as num).toDouble(),
              (loc[0] as num).toDouble(),
            ),
            distanceMeters: distance,
          ),
        );
      }
    }

    final totalMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
    final durationSec = (route['duration'] as num?)?.round() ?? 0;

    return ActiveNavigationRoute(
      destination: destination,
      destinationLabel: destinationLabel,
      polyline: polyline,
      steps: steps,
      totalDistanceKm: totalMeters / 1000.0,
      estimatedDuration: Duration(seconds: durationSec),
    );
  }

  /// Calcula la próxima maniobra y distancia restante según la posición actual.
  static NavigationGuide guideForPosition(
    ActiveNavigationRoute route,
    LatLng currentPosition,
  ) {
    final remainingKm =
        _distanceCalc.as(LengthUnit.Meter, currentPosition, route.destination) /
        1000.0;

    if (route.steps.isEmpty) {
      return NavigationGuide(
        instruction: 'Rumbo a ${route.destinationLabel}',
        roadName: route.destinationLabel,
        distanceToManeuverM: remainingKm * 1000,
        remainingKm: remainingKm,
        maneuver: ManeuverType.straight,
      );
    }

    // Buscar el paso más cercano por delante (saltando el punto de salida si ya avanzamos).
    var bestIndex = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < route.steps.length; i++) {
      final d = _distanceCalc.as(
        LengthUnit.Meter,
        currentPosition,
        route.steps[i].location,
      );
      if (d < bestDist) {
        bestDist = d;
        bestIndex = i;
      }
    }

    final nextIndex = (bestIndex + 1 < route.steps.length)
        ? bestIndex + 1
        : bestIndex;
    final step = route.steps[nextIndex];
    final distToStep = _distanceCalc.as(
      LengthUnit.Meter,
      currentPosition,
      step.location,
    );

    return NavigationGuide(
      instruction: step.instruction,
      roadName: step.roadName,
      distanceToManeuverM: distToStep,
      remainingKm: remainingKm,
      maneuver: step.maneuver,
    );
  }

  static ManeuverType _mapManeuver(String type, String modifier) {
    if (type == 'roundabout' || type == 'rotary') {
      return ManeuverType.roundabout;
    }
    if (modifier.contains('uturn')) return ManeuverType.uTurn;
    if (modifier.contains('left')) return ManeuverType.left;
    if (modifier.contains('right')) return ManeuverType.right;
    return ManeuverType.straight;
  }

  static String _spanishInstruction(String type, String modifier, String road) {
    if (type == 'arrive') return 'Has llegado a tu destino';
    if (type == 'depart') {
      return road.isNotEmpty ? 'Sal por $road' : 'Inicia el recorrido';
    }
    if (type == 'roundabout' || type == 'rotary') {
      return 'Toma la rotonda';
    }
    if (modifier.contains('uturn')) return 'Gira en U';
    if (modifier == 'slight left') return 'Mantente a la izquierda';
    if (modifier == 'slight right') return 'Mantente a la derecha';
    if (modifier.contains('left')) return 'Gira a la izquierda';
    if (modifier.contains('right')) return 'Gira a la derecha';
    return 'Continúa recto';
  }
}
