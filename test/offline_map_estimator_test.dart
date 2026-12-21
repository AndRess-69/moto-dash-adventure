import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/domain/models/offline_map_region.dart';

void main() {
  const madrid = LatLng(40.4168, -3.7038);

  test('estima una zona local dentro de los límites de OpenFreeMap', () {
    final estimate = OfflineDownloadEstimator.estimate(
      center: madrid,
      radiusKm: 20,
      minZoom: 8,
      maxZoom: 14,
    );

    expect(estimate.tileCount, greaterThan(0));
    expect(estimate.withinTileLimit, isTrue);
    expect(estimate.withinSizeLimit, isTrue);
    expect(estimate.canDownload, isTrue);
  });

  test('rechaza una descarga que pide demasiadas teselas', () {
    final estimate = OfflineDownloadEstimator.estimate(
      center: madrid,
      radiusKm: 500,
      minZoom: 5,
      maxZoom: 16,
    );

    expect(estimate.tileCount, greaterThan(OfflineDownloadEstimate.maxTiles));
    expect(estimate.withinTileLimit, isFalse);
    expect(estimate.canDownload, isFalse);
  });

  test('calcula límites geográficos alrededor del centro', () {
    final bounds = OfflineDownloadEstimator.boundsFor(madrid, 10);

    expect(bounds.$1, lessThan(madrid.longitude));
    expect(bounds.$2, greaterThan(madrid.longitude));
    expect(bounds.$3, lessThan(madrid.latitude));
    expect(bounds.$4, greaterThan(madrid.latitude));
  });
}
