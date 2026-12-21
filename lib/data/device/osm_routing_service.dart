import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../domain/models/navigation_guide.dart';
import '../../domain/models/navigation_route.dart';
import '../../domain/navigation/route_geometry.dart';

export '../../domain/models/navigation_route.dart';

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

class _CachedSearch {
  const _CachedSearch(this.results, this.createdAt);

  final List<PlaceSearchResult> results;
  final DateTime createdAt;
}

/// Servicio de búsqueda de destinos (Nominatim OSM) y cálculo de rutas
/// giro a giro por carretera (OSRM) sin claves privadas.
class OsmRoutingService {
  OsmRoutingService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  void dispose() => _client.close();
  static DateTime? _lastNominatimRequest;
  static Future<void> _nominatimQueue = Future<void>.value();
  static final Map<String, _CachedSearch> _searchCache = {};
  static const _searchCacheMaxEntries = 100;
  static const _searchCacheTtl = Duration(hours: 1);
  // Antes de publicar, completar el User-Agent con un canal de contacto mantenido.
  static const _headers = <String, String>{
    'User-Agent': 'MotoDashAdventure/0.1 (Android motorcycle dashboard)',
    'Accept-Language': 'es',
  };

  /// Limpia el estado estático compartido entre pruebas de búsqueda.
  static void resetSearchStateForTest() {
    _lastNominatimRequest = null;
    _nominatimQueue = Future<void>.value();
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
    final now = DateTime.now();
    if (cached != null && now.difference(cached.createdAt) < _searchCacheTtl) {
      return cached.results;
    }
    _searchCache.remove(cacheKey);

    final scheduled = _nominatimQueue;
    final next = scheduled.then((_) async {
      final last = _lastNominatimRequest;
      if (last != null) {
        final wait =
            const Duration(seconds: 1) - DateTime.now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      _lastNominatimRequest = DateTime.now();
    });
    _nominatimQueue = next.catchError((_) {});
    await scheduled;
    await next;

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
    final results = List<PlaceSearchResult>.unmodifiable(parsed);
    _storeSearch(cacheKey, results);
    return results;
  }

  static void _storeSearch(String key, List<PlaceSearchResult> results) {
    if (_searchCache.length >= _searchCacheMaxEntries) {
      final oldest = _searchCache.entries.reduce(
        (a, b) => a.value.createdAt.isBefore(b.value.createdAt) ? a : b,
      );
      _searchCache.remove(oldest.key);
    }
    _searchCache[key] = _CachedSearch(results, DateTime.now());
  }

  // El servidor público OSRM usa perfil 'driving'; no representa una ruta
  // específica para motocicletas. No cambiar hasta decidir proveedor/perfil.
  Future<ActiveNavigationRoute> fetchRoute(
    LatLng origin,
    LatLng destination, {
    required String destinationLabel,
    String destinationSubtitle = '',
    List<RouteWaypoint> stops = const [],
  }) async {
    final points = <LatLng>[
      origin,
      ...stops.map((stop) => stop.location),
      destination,
    ];
    final coordinatesPath = points
        .map((point) => '${point.longitude},${point.latitude}')
        .join(';');
    final path = '/route/v1/driving/$coordinatesPath';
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
        final ref = (stepMap['ref'] as String? ?? '').trim();
        final rawExit = maneuverMap['exit'];
        final exitNumber = rawExit is num ? rawExit.round() : null;
        final distance = (stepMap['distance'] as num?)?.toDouble() ?? 0.0;

        steps.add(
          RouteStep(
            maneuver: _mapManeuver(type, modifier),
            instruction: _spanishInstruction(
              type: type,
              modifier: modifier,
              road: road,
              ref: ref,
              exitNumber: exitNumber,
            ),
            roadName: road.isNotEmpty ? road : ref,
            location: LatLng(
              (loc[1] as num).toDouble(),
              (loc[0] as num).toDouble(),
            ),
            distanceMeters: distance,
            type: type,
            modifier: modifier,
            exitNumber: exitNumber,
            ref: ref,
          ),
        );
      }
    }

    final totalMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
    final durationSec = (route['duration'] as num?)?.round() ?? 0;

    return ActiveNavigationRoute(
      destination: destination,
      destinationLabel: destinationLabel,
      destinationSubtitle: destinationSubtitle,
      polyline: polyline,
      steps: steps,
      stops: List.unmodifiable(stops),
      totalDistanceKm: totalMeters / 1000.0,
      estimatedDuration: Duration(seconds: durationSec),
    );
  }

  /// Calcula la próxima maniobra y distancia restante sobre la polilínea real.
  static NavigationGuide guideForPosition(
    ActiveNavigationRoute route,
    LatLng currentPosition,
  ) {
    final progress = RouteGeometry.progress(route, currentPosition);
    return NavigationGuide(
      instruction: progress.nextInstruction,
      roadName: progress.nextRoadName.isEmpty
          ? route.destinationLabel
          : progress.nextRoadName,
      distanceToManeuverM: progress.distanceToNextStepM,
      remainingKm: progress.remainingKm,
      maneuver: progress.nextManeuver,
    );
  }

  static ManeuverType _mapManeuver(String type, String modifier) {
    if (type == 'arrive') return ManeuverType.arrive;
    if (type == 'depart') return ManeuverType.depart;
    if (type == 'roundabout' ||
        type == 'rotary' ||
        type == 'roundabout turn' ||
        type.startsWith('exit roundabout') ||
        type.startsWith('exit rotary')) {
      return ManeuverType.roundabout;
    }
    if (modifier.contains('uturn')) return ManeuverType.uTurn;
    if (modifier.contains('left')) return ManeuverType.left;
    if (modifier.contains('right')) return ManeuverType.right;
    return ManeuverType.straight;
  }

  static String _spanishInstruction({
    required String type,
    required String modifier,
    required String road,
    required String ref,
    required int? exitNumber,
  }) {
    final roadText = road.isNotEmpty ? road : ref;
    String withRoad(String sentence) =>
        roadText.isEmpty ? sentence : '$sentence por $roadText';
    String towardRoad(String sentence) =>
        roadText.isEmpty ? sentence : '$sentence hacia $roadText';

    if (type == 'arrive') return 'Has llegado a tu destino';
    if (type == 'depart') {
      return roadText.isEmpty
          ? 'Inicia el recorrido'
          : 'Inicia el recorrido por $roadText';
    }
    if (type == 'roundabout turn' || type == 'roundabout' || type == 'rotary') {
      final base = exitNumber == null
          ? 'Toma la rotonda'
          : 'Toma la salida $exitNumber de la rotonda';
      return towardRoad(base);
    }
    if (type.startsWith('exit roundabout') || type.startsWith('exit rotary')) {
      return towardRoad('Sal de la rotonda');
    }
    if (type == 'merge') {
      final base = modifier.contains('left')
          ? 'Incorpórate por la izquierda'
          : modifier.contains('right')
          ? 'Incorpórate por la derecha'
          : 'Incorpórate';
      return roadText.isEmpty ? base : '$base a $roadText';
    }
    if (type == 'on ramp') {
      return roadText.isEmpty
          ? 'Toma la incorporación'
          : 'Toma la incorporación hacia $roadText';
    }
    if (type == 'off ramp') {
      return roadText.isEmpty
          ? 'Toma la salida'
          : 'Toma la salida hacia $roadText';
    }
    if (type == 'fork') {
      if (modifier.contains('slight left') || modifier == 'left') {
        return withRoad('Mantente a la izquierda');
      }
      if (modifier.contains('slight right') || modifier == 'right') {
        return withRoad('Mantente a la derecha');
      }
      return roadText.isEmpty
          ? 'Mantente en el centro'
          : 'Mantente en el centro hacia $roadText';
    }
    if (type == 'use lane') {
      return roadText.isEmpty
          ? 'Mantente en el carril'
          : 'Mantente en el carril hacia $roadText';
    }
    if (modifier.contains('uturn')) return 'Gira en U';
    if (modifier.contains('sharp left')) return 'Gira cerrado a la izquierda';
    if (modifier.contains('sharp right')) return 'Gira cerrado a la derecha';
    if (modifier.contains('slight left')) {
      return withRoad('Mantente a la izquierda');
    }
    if (modifier.contains('slight right')) {
      return withRoad('Mantente a la derecha');
    }
    if (modifier.contains('left')) return withRoad('Gira a la izquierda');
    if (modifier.contains('right')) return withRoad('Gira a la derecha');
    if (modifier == 'straight') {
      return roadText.isEmpty
          ? 'Continúa recto'
          : 'Continúa recto por $roadText';
    }
    if (type == 'continue' || type == 'new name' || type == 'notification') {
      return withRoad('Continúa');
    }
    return withRoad('Continúa recto');
  }
}
