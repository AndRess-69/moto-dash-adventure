import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' as geo;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../core/platform/host_platform.dart';
import '../../domain/models/offline_map_region.dart';
import '../widgets/map/navigation_map.dart'
    show kOpenFreeMapDarkStyle, kOpenFreeMapLibertyStyle;

class OfflineMapState {
  const OfflineMapState({
    this.supported = false,
    this.isLoading = false,
    this.isBusy = false,
    this.regions = const [],
    this.error,
  });

  final bool supported;
  final bool isLoading;
  final bool isBusy;
  final List<OfflineMapRegion> regions;
  final String? error;

  bool get hasRegions => regions.isNotEmpty;

  OfflineMapState copyWith({
    bool? supported,
    bool? isLoading,
    bool? isBusy,
    List<OfflineMapRegion>? regions,
    String? error,
    bool clearError = false,
  }) {
    return OfflineMapState(
      supported: supported ?? this.supported,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      regions: regions ?? this.regions,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class OfflineMapController extends StateNotifier<OfflineMapState> {
  OfflineMapController()
    : _supported = !kIsWeb && isAndroidHost,
      super(
        OfflineMapState(
          supported: !kIsWeb && isAndroidHost,
          isLoading: !kIsWeb && isAndroidHost,
        ),
      ) {
    if (_supported) {
      unawaited(_initialize());
    }
  }

  final bool _supported;
  final Set<int> _downloading = <int>{};
  final Map<String, ml.DownloadRegionStatus> _pendingEvents = {};
  Timer? _pollTimer;

  Future<void> _initialize() async {
    try {
      await ml.setOfflineTileCountLimit(OfflineDownloadEstimate.maxTiles);
      await ml.setOfflineMaxConcurrentRequests(
        maxRequests: 4,
        maxRequestsPerHost: 4,
      );
      await refresh();
    } catch (error) {
      _setError('No se pudo preparar el almacenamiento offline: $error');
    }
  }

  Future<void> refresh() async {
    if (!_supported || !mounted) return;
    try {
      final regions = await ml.getListOfRegions();
      final views = <OfflineMapRegion>[];
      for (final region in regions) {
        ml.OfflineRegionStatus? status;
        try {
          status = await ml.getOfflineRegionStatus(region.id);
        } catch (_) {
          status = null;
        }
        final view = _toView(region, status);
        if (view.isComplete) {
          _downloading.remove(region.id);
        }
        views.add(view);
      }
      if (!mounted) return;
      state = state.copyWith(regions: views, isLoading: false);
      if (_downloading.isEmpty) _stopPolling();
    } catch (error) {
      _setError('No se pudieron leer los mapas descargados: $error');
    }
  }

  Future<String?> downloadAround({
    required geo.LatLng center,
    required double radiusKm,
    required double minZoom,
    required double maxZoom,
    String? name,
  }) {
    final bounds = OfflineDownloadEstimator.boundsFor(center, radiusKm);
    return downloadBounds(
      southwest: geo.LatLng(bounds.$3, bounds.$1),
      northeast: geo.LatLng(bounds.$4, bounds.$2),
      minZoom: minZoom,
      maxZoom: maxZoom,
      name: name,
    );
  }

  /// Descarga simultáneamente la misma selección en estilo claro y oscuro para
  /// que la zona siga siendo utilizable cuando cambie el tema del DASH.
  Future<String?> downloadBounds({
    required geo.LatLng southwest,
    required geo.LatLng northeast,
    required double minZoom,
    required double maxZoom,
    String? name,
  }) async {
    if (!_supported) {
      return 'Las descargas offline solo están disponibles en Android.';
    }
    if (southwest.latitude >= northeast.latitude ||
        southwest.longitude >= northeast.longitude) {
      const message = 'La selección rectangular no tiene un área válida.';
      _setError(message);
      return message;
    }
    final estimate = OfflineDownloadEstimator.estimateForBounds(
      southwest: southwest,
      northeast: northeast,
      minZoom: minZoom,
      maxZoom: maxZoom,
      styleCount: 2,
    );
    if (!estimate.withinTileLimit) {
      const message =
          'La zona supera el límite de 3000 teselas para claro + oscuro. '
          'Reduce el área o el zoom máximo.';
      _setError(message);
      return message;
    }
    if (!estimate.withinSizeLimit) {
      const message =
          'La estimación supera los 50 MB para claro + oscuro. '
          'Reduce el área o el zoom máximo.';
      _setError(message);
      return message;
    }

    final baseName = (name == null || name.trim().isEmpty)
        ? 'Zona ${southwest.latitude.toStringAsFixed(2)}, '
              '${southwest.longitude.toStringAsFixed(2)}'
        : name.trim();
    const styles = [
      (url: kOpenFreeMapLibertyStyle, key: 'light', label: 'Claro'),
      (url: kOpenFreeMapDarkStyle, key: 'dark', label: 'Oscuro'),
    ];
    final createdAt = DateTime.now().toUtc().toIso8601String();
    final mapBounds = ml.LatLngBounds(
      southwest: ml.LatLng(southwest.latitude, southwest.longitude),
      northeast: ml.LatLng(northeast.latitude, northeast.longitude),
    );
    final createdViews = <OfflineMapRegion>[];
    final createdIds = <int>[];

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      for (final style in styles) {
        final regionName = '$baseName · ${style.label}';
        final definition = ml.OfflineRegionDefinition(
          bounds: mapBounds,
          mapStyleUrl: style.url,
          minZoom: minZoom.floorToDouble(),
          maxZoom: maxZoom.floorToDouble(),
        );
        final region = await ml.downloadOfflineRegion(
          definition,
          metadata: {
            'name': regionName,
            'style': style.key,
            'created_at': createdAt,
          },
          onEvent: (event) {
            _handleDownloadEvent(regionName, event);
          },
        );
        _downloading.add(region.id);
        createdIds.add(region.id);
        final pending = _pendingEvents.remove(regionName);
        createdViews.add(_toView(region, _statusFromEvent(pending)));
      }
      if (!mounted) return null;
      final regions = <OfflineMapRegion>[
        for (final existing in state.regions)
          if (!createdIds.contains(existing.id)) existing,
        ...createdViews,
      ];
      state = state.copyWith(regions: regions, isBusy: false);
      _startPolling();
      return null;
    } catch (error) {
      for (final id in createdIds) {
        _downloading.remove(id);
        try {
          await ml.deleteOfflineRegion(id);
        } catch (_) {
          // Limpieza best-effort para no dejar una zona incompleta.
        }
      }
      state = state.copyWith(isBusy: false);
      final message = 'No se pudo iniciar la descarga: $error';
      _setError(message);
      return message;
    }
  }

  Future<void> pause(int id) async {
    if (!_supported) return;
    try {
      await ml.pauseOfflineRegionDownload(id);
      _downloading.remove(id);
      _replaceRegion(id, (region) => region.copyWith(isDownloading: false));
      await refresh();
    } catch (error) {
      _setError('No se pudo pausar la descarga: $error');
    }
  }

  Future<void> resume(int id) async {
    if (!_supported) return;
    _downloading.add(id);
    _replaceRegion(
      id,
      (region) => region.copyWith(isDownloading: true, isComplete: false),
    );
    try {
      await ml.resumeOfflineRegionDownload(id);
      _startPolling();
    } catch (error) {
      _downloading.remove(id);
      _replaceRegion(id, (region) => region.copyWith(isDownloading: false));
      _setError('No se pudo reanudar la descarga: $error');
    }
  }

  Future<void> delete(int id) async {
    if (!_supported) return;
    try {
      await ml.deleteOfflineRegion(id);
      _downloading.remove(id);
      _pendingEvents.clear();
      await refresh();
    } catch (error) {
      _setError('No se pudo borrar el mapa descargado: $error');
    }
  }

  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }

  void _handleDownloadEvent(String name, ml.DownloadRegionStatus event) {
    if (!mounted) return;
    _pendingEvents[name] = event;
    final index = state.regions.indexWhere(
      (region) => region.name == name && region.isDownloading,
    );
    if (index < 0) return;
    _applyEvent(index, event);
  }

  void _applyEvent(int index, ml.DownloadRegionStatus event) {
    final regions = List<OfflineMapRegion>.of(state.regions);
    final region = regions[index];
    switch (event) {
      case ml.InProgress():
        regions[index] = region.copyWith(
          isDownloading: true,
          isComplete: false,
          progress: event.progress,
          completedResources: event.completedResourceCount,
          requiredResources: event.requiredResourceCount,
          completedBytes: event.completedResourceSize,
        );
        state = state.copyWith(regions: regions, clearError: true);
      case ml.Success():
        _downloading.remove(region.id);
        regions[index] = region.copyWith(
          isDownloading: false,
          isComplete: true,
          progress: 1,
          completedResources: region.requiredResources,
        );
        state = state.copyWith(regions: regions, clearError: true);
        unawaited(refresh());
      case ml.Error():
        _downloading.remove(region.id);
        regions[index] = region.copyWith(isDownloading: false);
        state = state.copyWith(
          regions: regions,
          error:
              'Descarga detenida (${event.cause.code}): '
              '${event.cause.message ?? 'error desconocido'}',
        );
        unawaited(refresh());
    }
  }

  ml.OfflineRegionStatus? _statusFromEvent(ml.DownloadRegionStatus? event) {
    return switch (event) {
      ml.InProgress() => ml.OfflineRegionStatus(
        completedResourceCount: event.completedResourceCount,
        requiredResourceCount: event.requiredResourceCount,
        completedResourceSize: event.completedResourceSize,
        isComplete: false,
        downloadProgress: event.progress,
      ),
      ml.Success() => const ml.OfflineRegionStatus(
        completedResourceCount: 1,
        requiredResourceCount: 1,
        completedResourceSize: 0,
        isComplete: true,
        downloadProgress: 1,
      ),
      _ => null,
    };
  }

  OfflineMapRegion _toView(
    ml.OfflineRegion region,
    ml.OfflineRegionStatus? status,
  ) {
    final definition = region.definition;
    final metadataName = region.metadata['name'];
    final name = metadataName is String && metadataName.trim().isNotEmpty
        ? metadataName.trim()
        : 'Zona ${region.id}';
    final style = region.metadata['style'] == 'light' ? 'light' : 'dark';
    final complete = status?.isComplete ?? false;
    return OfflineMapRegion(
      id: region.id,
      name: name,
      southwest: geo.LatLng(
        definition.bounds.southwest.latitude,
        definition.bounds.southwest.longitude,
      ),
      northeast: geo.LatLng(
        definition.bounds.northeast.latitude,
        definition.bounds.northeast.longitude,
      ),
      minZoom: definition.minZoom,
      maxZoom: definition.maxZoom,
      isComplete: complete,
      isDownloading: !complete && _downloading.contains(region.id),
      progress: status?.downloadProgress.clamp(0.0, 1.0) ?? 0,
      completedResources: status?.completedResourceCount ?? 0,
      requiredResources: status?.requiredResourceCount ?? 0,
      completedBytes: status?.completedResourceSize ?? 0,
      style: style,
    );
  }

  void _replaceRegion(
    int id,
    OfflineMapRegion Function(OfflineMapRegion region) update,
  ) {
    if (!mounted) return;
    final index = state.regions.indexWhere((region) => region.id == id);
    if (index < 0) return;
    final regions = List<OfflineMapRegion>.of(state.regions);
    regions[index] = update(regions[index]);
    state = state.copyWith(regions: regions);
  }

  void _startPolling() {
    _pollTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(refresh());
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _setError(String message) {
    if (!mounted) return;
    state = state.copyWith(isLoading: false, isBusy: false, error: message);
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}

final offlineMapControllerProvider =
    StateNotifierProvider<OfflineMapController, OfflineMapState>(
      (ref) => OfflineMapController(),
    );
