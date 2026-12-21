import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

class OfflineMapRegion {
  const OfflineMapRegion({
    required this.id,
    required this.name,
    required this.southwest,
    required this.northeast,
    required this.minZoom,
    required this.maxZoom,
    required this.isComplete,
    required this.isDownloading,
    required this.progress,
    required this.completedResources,
    required this.requiredResources,
    required this.completedBytes,
    this.style = 'dark',
  });

  final int id;
  final String name;
  final LatLng southwest;
  final LatLng northeast;
  final double minZoom;
  final double maxZoom;
  final bool isComplete;
  final bool isDownloading;
  final double progress;
  final int completedResources;
  final int requiredResources;
  final int completedBytes;

  /// 'light' o 'dark'. Las descargas nuevas guardan ambos estilos.
  final String style;

  String get styleLabel => style == 'light' ? 'CLARO' : 'OSCURO';

  bool get canResume => !isComplete && !isDownloading;

  String get sizeLabel {
    if (completedBytes <= 0) return 'Sin datos';
    if (completedBytes < 1024 * 1024) {
      return '${(completedBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(completedBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  OfflineMapRegion copyWith({
    bool? isComplete,
    bool? isDownloading,
    double? progress,
    int? completedResources,
    int? requiredResources,
    int? completedBytes,
  }) {
    return OfflineMapRegion(
      id: id,
      name: name,
      southwest: southwest,
      northeast: northeast,
      minZoom: minZoom,
      maxZoom: maxZoom,
      isComplete: isComplete ?? this.isComplete,
      isDownloading: isDownloading ?? this.isDownloading,
      progress: progress ?? this.progress,
      completedResources: completedResources ?? this.completedResources,
      requiredResources: requiredResources ?? this.requiredResources,
      completedBytes: completedBytes ?? this.completedBytes,
      style: style,
    );
  }
}

class OfflineDownloadEstimate {
  const OfflineDownloadEstimate({
    required this.tileCount,
    required this.estimatedBytes,
    this.styleCount = 1,
  });

  static const maxTiles = 3000;
  static const maxBytes = 50 * 1024 * 1024;
  static const estimatedBytesPerTile = 16000;

  final int tileCount;
  final int estimatedBytes;
  final int styleCount;

  bool get withinTileLimit => tileCount <= maxTiles;
  bool get withinSizeLimit => estimatedBytes <= maxBytes;
  bool get canDownload => withinTileLimit && withinSizeLimit;

  String get tileLabel => tileCount > maxTiles
      ? 'Más de $maxTiles teselas'
      : '$tileCount teselas${styleCount > 1 ? ' ($styleCount estilos)' : ''}';

  String get sizeLabel {
    final mb = estimatedBytes / (1024 * 1024);
    return '~${mb.toStringAsFixed(1)} MB';
  }
}

abstract final class OfflineDownloadEstimator {
  static OfflineDownloadEstimate estimate({
    required LatLng center,
    required double radiusKm,
    required double minZoom,
    required double maxZoom,
    int styleCount = 1,
  }) {
    final bounds = boundsFor(center, radiusKm);
    return estimateForBounds(
      southwest: LatLng(bounds.$3, bounds.$1),
      northeast: LatLng(bounds.$4, bounds.$2),
      minZoom: minZoom,
      maxZoom: maxZoom,
      styleCount: styleCount,
    );
  }

  static OfflineDownloadEstimate estimateForBounds({
    required LatLng southwest,
    required LatLng northeast,
    required double minZoom,
    required double maxZoom,
    int styleCount = 1,
  }) {
    final minZ = minZoom.floor().clamp(0, 22);
    final maxZ = maxZoom.floor().clamp(minZ, 22);
    final westLon = math.min(southwest.longitude, northeast.longitude);
    final eastLon = math.max(southwest.longitude, northeast.longitude);
    final southLat = math.min(southwest.latitude, northeast.latitude);
    final northLat = math.max(southwest.latitude, northeast.latitude);
    var count = 0;
    for (var z = minZ; z <= maxZ; z++) {
      final west = _lonToTileX(westLon, z);
      final east = _lonToTileX(eastLon, z);
      final north = _latToTileY(northLat, z);
      final south = _latToTileY(southLat, z);
      count += (east - west + 1) * (south - north + 1);
    }
    final styles = math.max(1, styleCount).toInt();
    final total = count * styles;
    return OfflineDownloadEstimate(
      tileCount: total,
      estimatedBytes: total * OfflineDownloadEstimate.estimatedBytesPerTile,
      styleCount: styles,
    );
  }

  static (double, double, double, double) boundsFor(
    LatLng center,
    double radiusKm,
  ) {
    final latDelta = radiusKm / 111.32;
    final cosLat = math.cos(center.latitude * math.pi / 180).abs();
    final lonDelta = radiusKm / (111.32 * math.max(cosLat, 0.01));
    final south = (center.latitude - latDelta).clamp(-85.0, 85.0);
    final north = (center.latitude + latDelta).clamp(-85.0, 85.0);
    final west = _normalizeLon(center.longitude - lonDelta);
    final east = _normalizeLon(center.longitude + lonDelta);
    return (west, east, south, north);
  }

  static int _lonToTileX(double longitude, int zoom) {
    final n = 1 << zoom;
    return ((longitude + 180.0) / 360.0 * n).floor().clamp(0, n - 1);
  }

  static int _latToTileY(double latitude, int zoom) {
    final n = 1 << zoom;
    final lat = latitude.clamp(-85.05112878, 85.05112878);
    final rad = lat * math.pi / 180;
    return ((1.0 - math.log(math.tan(rad) + 1.0 / math.cos(rad)) / math.pi) /
            2.0 *
            n)
        .floor()
        .clamp(0, n - 1);
  }

  static double _normalizeLon(double longitude) {
    var result = longitude;
    while (result < -180) {
      result += 360;
    }
    while (result > 180) {
      result -= 360;
    }
    return result;
  }
}
