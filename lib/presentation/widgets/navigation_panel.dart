import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/adventure_colors.dart';
import '../../data/device/android_device_bridge.dart';
import '../../domain/models/navigation_guide.dart';
import '../../domain/models/service_state.dart';
import '../providers/dashboard_providers.dart';
import '../providers/settings_providers.dart';
import 'adventure_panel.dart';

class NavigationPanel extends ConsumerStatefulWidget {
  const NavigationPanel({
    super.key,
    this.expanded = false,
    this.showManeuver = true,
  });

  final bool expanded;
  final bool showManeuver;

  @override
  ConsumerState<NavigationPanel> createState() => _NavigationPanelState();
}

class _NavigationPanelState extends ConsumerState<NavigationPanel> {
  final MapController _mapController = MapController();
  bool _followGps = true;
  bool _mapReady = false;
  bool _tileError = false;
  bool _tileRecoveryPending = false;
  int _tileRetry = 0;
  int _consecutiveTileErrors = 0;
  late TileProvider _tileProvider;

  @override
  void initState() {
    super.initState();
    _followGps = ref.read(appSettingsProvider).followGps;
    _tileProvider = _newTileProvider();
  }

  TileProvider _newTileProvider() => ref.read(mapTileProviderFactoryProvider)();

  void _registerTileDisplayed(TileImage tile) {
    if (tile.loadError || !tile.readyToDisplay) return;
    if (!_tileError && _consecutiveTileErrors == 0) return;
    if (_tileRecoveryPending) return;
    _tileRecoveryPending = true;
    final errorsAtSchedule = _consecutiveTileErrors;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tileRecoveryPending = false;
      if (!mounted || _consecutiveTileErrors != errorsAtSchedule) return;
      if (!_tileError && _consecutiveTileErrors == 0) return;
      setState(() {
        _tileError = false;
        _consecutiveTileErrors = 0;
      });
    });
  }

  void _centerOn(LatLng target, {double? zoom}) {
    if (!_mapReady) return;
    _mapController.move(target, zoom ?? _mapController.camera.zoom);
  }

  void _adjustZoom(double delta) {
    if (!_mapReady) return;
    final nextZoom = (_mapController.camera.zoom + delta).clamp(3.0, 18.0);
    _mapController.move(_mapController.camera.center, nextZoom);
  }

  Future<void> _setCustomDestination(LatLng target, String label) async {
    await ref.read(activeRouteProvider.notifier).setDestination(target, label);
    if (!mounted) return;
    final routeState = ref.read(activeRouteProvider);
    final polyline = routeState.route?.polyline;
    if (_mapReady && polyline != null && polyline.length >= 2) {
      setState(() => _followGps = false);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(polyline),
          padding: const EdgeInsets.all(48),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(telemetryModeProvider);
    final mapSettings = ref.watch(appSettingsProvider);
    ref.listen<bool>(
      appSettingsProvider.select((settings) => settings.followGps),
      (_, next) {
        if (mounted && _followGps != next) setState(() => _followGps = next);
      },
    );
    final isLive = mode == TelemetryMode.live;
    final trail = ref.watch(activeMapTrailProvider);
    final marker = ref.watch(activeMapPositionProvider);
    final liveSnapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
    final gpsConnected = ref.watch(gpsConnectedProvider);
    final activeRouteState = ref.watch(activeRouteProvider);
    final activeRoute = activeRouteState.route;
    final guide = ref.watch(navigationGuideProvider);
    final initialCenter =
        marker ?? activeRoute?.destination ?? kNeutralMapCenter;
    final initialZoom = marker == null && activeRoute == null
        ? 2.0
        : mapSettings.initialZoom;

    ref.listen<LatLng?>(activeMapPositionProvider, (_, next) {
      if (next != null && _followGps && mapSettings.followGps && isLive) {
        _centerOn(next);
      }
    });

    final title = 'MAPA · NAVEGACIÓN';
    final trailing = isLive
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AdventureColors.greenDark,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              gpsConnected ? 'EN VIVO' : 'BUSCANDO',
              style: const TextStyle(
                color: AdventureColors.cyan,
                fontFamily: 'BarlowCondensed',
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
            ),
          )
        : const SizedBox.shrink();

    final polylines = <Polyline>[
      if (activeRoute != null && activeRoute.polyline.length >= 2)
        Polyline(
          points: activeRoute.polyline,
          strokeWidth: 6,
          color: AdventureColors.iceBlue,
          borderStrokeWidth: 2,
          borderColor: AdventureColors.graphite,
        ),
      if (trail.length >= 2 && (activeRoute == null || isLive))
        Polyline(
          points: trail,
          strokeWidth: 4.5,
          color: AdventureColors.cyan,
          borderStrokeWidth: 1.5,
          borderColor: AdventureColors.graphite,
        ),
    ];

    final markers = <Marker>[
      if (activeRoute != null)
        Marker(
          point: activeRoute.destination,
          width: 34,
          height: 34,
          child: const _DestinationMarker(),
        ),
      if (isLive && gpsConnected && liveSnapshot?.currentLatLng != null)
        Marker(
          point: liveSnapshot!.currentLatLng!,
          width: 42,
          height: 42,
          child: const _PositionMarker(),
        ),
    ];

    return AdventurePanel(
      title: title,
      trailing: trailing,
      padding: const EdgeInsets.all(10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 240;
          return Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    children: [
                      const Positioned.fill(child: _MapBackdrop()),
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: initialCenter,
                          initialZoom: initialZoom,
                          minZoom: 3,
                          maxZoom: 18,
                          backgroundColor: Colors.transparent,
                          onMapReady: () {
                            _mapReady = true;
                          },
                          onLongPress: widget.expanded
                              ? (_, latLng) {
                                  unawaited(
                                    _setCustomDestination(
                                      latLng,
                                      'Punto en mapa (${latLng.latitude.toStringAsFixed(3)}, ${latLng.longitude.toStringAsFixed(3)})',
                                    ),
                                  );
                                }
                              : null,
                          onPositionChanged: (_, hasGesture) {
                            if (hasGesture && _followGps) {
                              setState(() => _followGps = false);
                              ref
                                  .read(appSettingsProvider.notifier)
                                  .setFollowGps(false);
                            }
                          },
                          interactionOptions: const InteractionOptions(
                            flags:
                                InteractiveFlag.all & ~InteractiveFlag.rotate,
                          ),
                        ),
                        children: [
                          TileLayer(
                            key: ValueKey<int>(_tileRetry),
                            urlTemplate:
                                'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                            fallbackUrl:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName:
                                'com.example.moto_dash_adventure',
                            tileProvider: _tileProvider,
                            maxNativeZoom: 19,
                            maxZoom: 18,
                            tileBuilder: (context, tileWidget, tile) {
                              _registerTileDisplayed(tile);
                              return tileWidget;
                            },
                            errorTileCallback: (tile, error, stackTrace) {
                              _consecutiveTileErrors++;
                              final statusCode =
                                  RegExp(
                                    r'\b[45]\d{2}\b',
                                  ).firstMatch(error.toString())?.group(0) ??
                                  'no disponible';
                              final coordinates = tile.coordinates;
                              debugPrint(
                                'Map tile error HTTP=$statusCode '
                                '${coordinates.z}/${coordinates.x}/${coordinates.y}: '
                                '$error',
                              );
                              if (_consecutiveTileErrors >= 4 &&
                                  !_tileError &&
                                  mounted) {
                                setState(() => _tileError = true);
                              }
                            },
                          ),
                          if (polylines.isNotEmpty)
                            PolylineLayer(polylines: polylines),
                          MarkerLayer(markers: markers),
                          RichAttributionWidget(
                            attributions: [
                              TextSourceAttribution(
                                '© OpenStreetMap contributors',
                                onTap: () =>
                                    AndroidDeviceBridge.openExternalUrl(
                                      'https://www.openstreetmap.org/copyright',
                                    ),
                              ),
                              TextSourceAttribution(
                                '© CARTO',
                                onTap: () =>
                                    AndroidDeviceBridge.openExternalUrl(
                                      'https://carto.com/attributions',
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isLive)
                              _LiveStatusTag(
                                message: gpsConnected
                                    ? (liveSnapshot?.statusMessage ??
                                          'GPS activo')
                                    : 'Sin GPS reciente',
                                needsLocationAction:
                                    liveSnapshot?.status ==
                                    ServiceStatus.unavailable,
                                onActionTap: () {
                                  unawaited(
                                    AndroidDeviceBridge.openLocationSettings(),
                                  );
                                },
                              )
                            else
                              const _LiveStatusTag(
                                message: 'Sin GPS',
                                needsLocationAction: true,
                              ),
                            if (activeRoute != null &&
                                (activeRouteState.isRecalculating ||
                                    activeRouteState.isOffRoute)) ...[
                              const SizedBox(height: 6),
                              _RouteStateTag(
                                isRecalculating:
                                    activeRouteState.isRecalculating,
                              ),
                            ],

                            if (_tileError) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AdventureColors.graphite.withValues(
                                    alpha: 0.9,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AdventureColors.orange.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'No se pudieron cargar varias teselas',
                                      style: TextStyle(
                                        color: AdventureColors.orange,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Semantics(
                                      button: true,
                                      label: 'Reintentar carga del mapa',
                                      child: InkWell(
                                        onTap: () {
                                          setState(() {
                                            _consecutiveTileErrors = 0;
                                            _tileError = false;
                                            _tileProvider = _newTileProvider();
                                            _tileRetry++;
                                          });
                                        },
                                        borderRadius: BorderRadius.circular(4),
                                        child: const Padding(
                                          padding: EdgeInsets.all(2),
                                          child: Icon(
                                            Icons.refresh,
                                            size: 14,
                                            color: AdventureColors.cyan,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (widget.expanded)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _MapActionButton(
                                icon: _followGps
                                    ? Icons.gps_fixed
                                    : Icons.my_location,
                                tooltip: _followGps
                                    ? 'Siguiendo posición'
                                    : 'Centrar en moto',
                                active: _followGps,
                                onTap: () {
                                  if (marker == null) return;
                                  setState(() => _followGps = true);
                                  _centerOn(marker, zoom: 16.0);
                                },
                              ),
                              const SizedBox(height: 6),
                              _MapActionButton(
                                icon: Icons.add,
                                tooltip: 'Acercar mapa',
                                onTap: () => _adjustZoom(1.0),
                              ),
                              const SizedBox(height: 6),
                              _MapActionButton(
                                icon: Icons.remove,
                                tooltip: 'Alejar mapa',
                                onTap: () => _adjustZoom(-1.0),
                              ),
                              if (isLive) ...[
                                const SizedBox(height: 6),
                                _MapActionButton(
                                  icon: Icons.restart_alt,
                                  tooltip: 'Reiniciar viaje',
                                  onTap: () {
                                    ref
                                        .read(liveGpsTrackerProvider)
                                        .resetTrip();
                                  },
                                ),
                              ],
                              if (activeRoute != null) ...[
                                const SizedBox(height: 6),
                                _MapActionButton(
                                  icon: Icons.alt_route,
                                  tooltip: activeRouteState.isRecalculating
                                      ? 'Recalculando ruta'
                                      : 'Recalcular ruta',
                                  active: activeRouteState.isRecalculating,
                                  onTap: () => unawaited(
                                    ref
                                        .read(activeRouteProvider.notifier)
                                        .recalculateNow(),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.showManeuver) ...[
                SizedBox(height: compact ? 6 : 10),
                ManeuverSummaryCard(guide: guide, compact: compact),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Tarjeta reutilizable de próxima maniobra para DASH y MAPA.
///
/// [vertical] apila la información para paneles laterales estrechos. [bare]
/// omite el fondo cuando se coloca dentro de otro [AdventurePanel].
class ManeuverSummaryCard extends StatelessWidget {
  const ManeuverSummaryCard({
    super.key,
    required this.guide,
    this.compact = false,
    this.vertical = false,
    this.bare = false,
    this.featured = false,
    this.onTap,
    this.onClose,
  });

  final NavigationGuide guide;
  final bool compact;
  final bool vertical;
  final bool bare;
  final bool featured;
  final VoidCallback? onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    if (featured) {
      return _FeaturedManeuverCard(
        guide: guide,
        onTap: onTap,
        onClose: onClose,
      );
    }

    final content = vertical
        ? _VerticalManeuver(guide: guide, compact: compact)
        : _HorizontalManeuver(guide: guide, compact: compact);
    if (bare) return content;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: AdventureColors.graphite.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdventureColors.cyan.withValues(alpha: 0.12)),
      ),
      child: content,
    );
  }
}

/// Tarjeta compacta de próxima maniobra para DASH cuando el mapa está activo.
class _FeaturedManeuverCard extends StatelessWidget {
  const _FeaturedManeuverCard({required this.guide, this.onTap, this.onClose});

  final NavigationGuide guide;
  final VoidCallback? onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final scale = (height / 240).clamp(0.38, 1.0);
        final tight = height < 150 || width < 260;
        final showFooter = height >= 118;
        final padding = (tight ? 8.0 : 16.0) * scale.clamp(0.6, 1.0);
        final iconSize = (78 * scale).clamp(38.0, 78.0);
        final labelSize = (13 * scale).clamp(7.0, 13.0);
        final distanceSize = (50 * scale).clamp(24.0, 50.0);
        final instructionSize = (19 * scale).clamp(11.0, 19.0);
        final streetSize = (14 * scale).clamp(9.0, 14.0);
        final bottomLabelSize = (13 * scale).clamp(7.0, 13.0);
        final remainingSize = (24 * scale).clamp(13.0, 24.0);
        final distance = _distanceParts(guide.distanceToManeuverM);

        final card = Container(
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: AdventureColors.graphiteLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AdventureColors.cyan.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: iconSize,
                    height: iconSize,
                    decoration: BoxDecoration(
                      color: AdventureColors.greenDark,
                      borderRadius: BorderRadius.circular(16 * scale),
                    ),
                    child: Icon(
                      _maneuverIcon(guide.maneuver),
                      color: AdventureColors.cyan,
                      size: iconSize * 0.64,
                    ),
                  ),
                  SizedBox(width: 12 * scale),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'PRÓXIMA MANIOBRA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AdventureColors.muted,
                                  fontFamily: 'BarlowCondensed',
                                  fontSize: labelSize,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: labelSize * 0.14,
                                ),
                              ),
                            ),
                            if (onClose != null)
                              Semantics(
                                button: true,
                                label: 'Ocultar indicaciones del mapa',
                                child: InkWell(
                                  onTap: onClose,
                                  borderRadius: BorderRadius.circular(999),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.close,
                                      size: (16 * scale).clamp(12.0, 16.0),
                                      color: AdventureColors.muted,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                distance.$1,
                                style: TextStyle(
                                  color: AdventureColors.white,
                                  fontFamily: 'BarlowCondensed',
                                  fontSize: distanceSize,
                                  height: 0.95,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(width: 4 * scale),
                              Text(
                                distance.$2,
                                style: TextStyle(
                                  color: AdventureColors.soft,
                                  fontFamily: 'BarlowCondensed',
                                  fontSize: distanceSize * 0.50,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          guide.instruction,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AdventureColors.white,
                            fontFamily: 'Barlow',
                            fontSize: instructionSize,
                            height: 1.05,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          guide.roadName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AdventureColors.soft,
                            fontFamily: 'Barlow',
                            fontSize: streetSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (showFooter)
                Container(
                  padding: EdgeInsets.only(top: 8 * scale),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFF26303A))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Destino a',
                                style: TextStyle(
                                  color: AdventureColors.muted,
                                  fontFamily: 'Barlow',
                                  fontSize: bottomLabelSize,
                                ),
                              ),
                              SizedBox(width: 8 * scale),
                              Text(
                                '${guide.remainingKm.toStringAsFixed(1).replaceAll('.', ',')} km',
                                style: TextStyle(
                                  color: AdventureColors.white,
                                  fontFamily: 'BarlowCondensed',
                                  fontSize: remainingSize,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: 6 * scale),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 9 * scale,
                              vertical: 4 * scale,
                            ),
                            decoration: BoxDecoration(
                              color: AdventureColors.greenDark,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6 * scale,
                                  height: 6 * scale,
                                  decoration: const BoxDecoration(
                                    color: AdventureColors.cyan,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                SizedBox(width: 5 * scale),
                                Text(
                                  'GPS conectado',
                                  style: TextStyle(
                                    color: AdventureColors.cyan,
                                    fontFamily: 'BarlowCondensed',
                                    fontSize: (13 * scale).clamp(7.0, 13.0),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );

        if (onTap == null) return card;
        return Semantics(
          button: true,
          label: 'Abrir pantalla de mapa',
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: card),
          ),
        );
      },
    );
  }
}

class _HorizontalManeuver extends StatelessWidget {
  const _HorizontalManeuver({required this.guide, required this.compact});

  final NavigationGuide guide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconBox = compact ? 34.0 : 42.0;
    return Row(
      children: [
        _ManeuverIconBox(size: iconBox, compact: compact, guide: guide),
        SizedBox(width: compact ? 7 : 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                guide.instruction,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AdventureColors.white,
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                guide.roadName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AdventureColors.muted,
                  fontSize: compact ? 8 : 9,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: compact ? 6 : 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              _formatDistance(guide.distanceToManeuverM),
              style: TextStyle(
                color: AdventureColors.orange,
                fontSize: compact ? 14 : 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'RESTAN ${guide.remainingKm.toStringAsFixed(1)} km',
              style: TextStyle(
                color: AdventureColors.muted,
                fontSize: compact ? 7 : 8,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VerticalManeuver extends StatelessWidget {
  const _VerticalManeuver({required this.guide, required this.compact});

  final NavigationGuide guide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconBox = compact ? 34.0 : 42.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _ManeuverIconBox(size: iconBox, compact: compact, guide: guide),
            SizedBox(width: compact ? 7 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    guide.instruction,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AdventureColors.white,
                      fontSize: compact ? 10 : 12,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    guide.roadName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AdventureColors.muted,
                      fontSize: compact ? 7 : 9,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 6 : 10),
        Row(
          children: [
            Expanded(
              child: _DistanceBlock(
                label: 'A MANIOBRA',
                value: _formatDistance(guide.distanceToManeuverM),
                color: AdventureColors.orange,
                compact: compact,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _DistanceBlock(
                label: 'RESTANTE',
                value: '${guide.remainingKm.toStringAsFixed(1)} km',
                color: AdventureColors.iceBlue,
                compact: compact,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DistanceBlock extends StatelessWidget {
  const _DistanceBlock({
    required this.label,
    required this.value,
    required this.color,
    required this.compact,
  });

  final String label;
  final String value;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AdventureColors.muted,
            fontSize: compact ? 6 : 7,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: color,
              fontSize: compact ? 16 : 22,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ),
      ],
    );
  }
}

class _ManeuverIconBox extends StatelessWidget {
  const _ManeuverIconBox({
    required this.size,
    required this.compact,
    required this.guide,
  });

  final double size;
  final bool compact;
  final NavigationGuide guide;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AdventureColors.cyan.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdventureColors.cyan.withValues(alpha: 0.4)),
      ),
      child: Icon(
        _maneuverIcon(guide.maneuver),
        color: AdventureColors.cyan,
        size: compact ? 20 : 24,
      ),
    );
  }
}

class _RouteStateTag extends StatelessWidget {
  const _RouteStateTag({required this.isRecalculating});

  final bool isRecalculating;

  @override
  Widget build(BuildContext context) {
    final color = isRecalculating
        ? AdventureColors.cyan
        : AdventureColors.orange;
    return Container(
      key: const Key('route-recalculation-status'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AdventureColors.graphite.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isRecalculating ? Icons.sync : Icons.alt_route,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            isRecalculating ? 'RECALCULANDO RUTA…' : 'FUERA DE RUTA',
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveStatusTag extends StatelessWidget {
  const _LiveStatusTag({
    required this.message,
    this.needsLocationAction = false,
    this.onActionTap,
  });

  final String message;
  final bool needsLocationAction;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final color = needsLocationAction
        ? AdventureColors.orange
        : AdventureColors.cyan;

    return InkWell(
      onTap: needsLocationAction ? onActionTap : null,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AdventureColors.graphite.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.65)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              needsLocationAction ? Icons.location_off : Icons.gps_fixed,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 5),
            Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
            if (needsLocationAction) ...[
              const SizedBox(width: 6),
              const Text(
                '· ABRIR AJUSTES',
                style: TextStyle(
                  color: AdventureColors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapBackdrop extends StatelessWidget {
  const _MapBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF24323D), Color(0xFF11181D)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.map_outlined,
              size: 44,
              color: AdventureColors.cyan.withValues(alpha: 0.22),
            ),
            const SizedBox(height: 6),
            Text(
              'CARGANDO MAPA',
              style: TextStyle(
                color: AdventureColors.iceBlue.withValues(alpha: 0.45),
                fontFamily: 'BarlowCondensed',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapActionButton extends StatelessWidget {
  const _MapActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? AdventureColors.greenDark.withValues(alpha: 0.94)
            : AdventureColors.graphite.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active
                    ? AdventureColors.cyan
                    : AdventureColors.soft.withValues(alpha: 0.25),
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: active ? AdventureColors.cyan : AdventureColors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _PositionMarker extends StatelessWidget {
  const _PositionMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AdventureColors.cyan.withValues(alpha: 0.25),
        border: Border.all(
          color: AdventureColors.cyan.withValues(alpha: 0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AdventureColors.cyan.withValues(alpha: 0.45),
            blurRadius: 14,
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AdventureColors.cyan,
          ),
          child: const Icon(
            Icons.navigation,
            size: 13,
            color: AdventureColors.graphite,
          ),
        ),
      ),
    );
  }
}

class _DestinationMarker extends StatelessWidget {
  const _DestinationMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AdventureColors.orange.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: AdventureColors.orange),
      ),
      child: const Icon(Icons.flag, size: 16, color: AdventureColors.orange),
    );
  }
}

IconData _maneuverIcon(ManeuverType maneuver) {
  return switch (maneuver) {
    ManeuverType.left => Icons.turn_left,
    ManeuverType.right => Icons.turn_right,
    ManeuverType.straight => Icons.straight,
    ManeuverType.roundabout => Icons.roundabout_left,
    ManeuverType.uTurn => Icons.u_turn_left,
  };
}

String _formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

(String, String) _distanceParts(double meters) {
  if (meters < 1000) {
    return (meters.round().toString(), 'm');
  }
  return ((meters / 1000).toStringAsFixed(1).replaceAll('.', ','), 'km');
}
