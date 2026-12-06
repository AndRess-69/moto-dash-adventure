import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/data/device/osm_routing_service.dart';

void main() {
  setUp(OsmRoutingService.resetSearchStateForTest);

  group('OsmRoutingService búsqueda', () {
    test('envía viewbox limitado y bounded cerca de la posición', () async {
      Uri? captured;
      final service = OsmRoutingService(
        client: MockClient((request) async {
          captured = request.url;
          return http.Response('[]', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.searchDestination(
        'farmacia',
        near: const LatLng(4.8, -75.7),
      );

      expect(captured, isNotNull);
      expect(captured!.host, 'nominatim.openstreetmap.org');
      expect(captured!.queryParameters['bounded'], '1');
      final box = captured!.queryParameters['viewbox']!
          .split(',')
          .map(double.parse)
          .toList();
      expect(box[0], closeTo(-76.5, 1e-9));
      expect(box[1], closeTo(5.6, 1e-9));
      expect(box[2], closeTo(-74.9, 1e-9));
      expect(box[3], closeTo(4.0, 1e-9));
    });

    test('no limita la búsqueda sin posición cercana', () async {
      Uri? captured;
      final service = OsmRoutingService(
        client: MockClient((request) async {
          captured = request.url;
          return http.Response('[]', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.searchDestination('Cali');

      expect(captured, isNotNull);
      expect(captured!.queryParameters.containsKey('viewbox'), isFalse);
      expect(captured!.queryParameters.containsKey('bounded'), isFalse);
    });

    test('reutiliza la caché para la misma consulta y posición', () async {
      var requests = 0;
      final service = OsmRoutingService(
        client: MockClient((request) async {
          requests++;
          return http.Response('[]', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.searchDestination('taller', near: const LatLng(4.8, -75.7));
      await service.searchDestination('taller', near: const LatLng(4.8, -75.7));

      expect(requests, 1);
    });
  });
}
