import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/adventure_colors.dart';
import '../../data/device/android_device_bridge.dart';
import '../../data/device/voice_guidance_service.dart';
import '../../domain/models/navigation_guide.dart';
import '../../domain/models/service_state.dart';
import '../providers/dashboard_providers.dart';
import '../providers/heading_providers.dart';
import '../providers/settings_providers.dart';
import 'adventure_panel.dart';
import 'map/navigation_map.dart';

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
  final NavigationMapHandle _mapHandle = NavigationMapHandle();
  final ValueNotifier<double> _mapBearing = ValueNotifier(0);
  bool _followGps = true;
  bool _mapReady = false;
  bool _mapError = false;
  bool _hasCenteredOnFirstFix = false;
  bool _userInteracted = false;
  int _mapRetry = 0;
  int _resetNorthToken = 0;
  String? _spokenInstruction;
  int _spokenBand = -1;

  @override
  void initState() {
    super.initState();
    _followGps = ref.read(appSettingsProvider).followGps;
  }

  @override
  void dispose() {
    _mapBearing.dispose();
    super.dispose();
  }

  Future<void> _centerOn(
    LatLng target, {
    double? zoom,
    double bearing = 0,
    double tilt = 0,
  }) async {
    if (!_mapReady) return;
    await _mapHandle.centerOn(target, zoom: zoom, bearing: bearing, tilt: tilt);
  }

  Future<void> _adjustZoom(double delta) async {
    if (!_mapReady) return;
    _userInteracted = true;
    final navigating = ref.read(activeRouteProvider).route != null;
    if (navigating && _followGps) {
      setState(() => _followGps = false);
      await ref.read(appSettingsProvider.notifier).setFollowGps(false);
      if (!mounted) return;
    }
    await _mapHandle.zoomBy(delta);
  }

  double _freeLocationZoom(double initialZoom) {
    return (initialZoom + 1.5).clamp(16.0, 17.0).toDouble();
  }

  Future<void> _setCustomDestination(LatLng target, String label) async {
    await ref.read(activeRouteProvider.notifier).setDestination(target, label);
  }

  void _retryMap() {
    setState(() {
      _mapReady = false;
      _mapError = false;
      _mapRetry++;
    });
  }

  void _handleMapReady() {
    if (!mounted) return;
    setState(() {
      _mapReady = true;
      _mapError = false;
    });
  }

  void _handleMapTimeout() {
    if (!mounted || _mapReady) return;
    setState(() => _mapError = true);
  }

  void _handleMapGesture() {
    _userInteracted = true;
    if (!_followGps) return;
    final navigating = ref.read(activeRouteProvider).route != null;
    setState(() => _followGps = false);
    if (navigating) {
      unawaited(ref.read(appSettingsProvider.notifier).setFollowGps(false));
    }
  }

  void _handleCameraChanged(double bearing, double zoom, double tilt) {
    if (!mounted) return;
    if ((bearing - _mapBearing.value).abs() >= 0.2) {
      _mapBearing.value = bearing;
    }
  }

  void _handleRouteTransition(
    ActiveRouteState? previous,
    ActiveRouteState next,
  ) {
    final wasNavigating = previous?.route != null;
    final isNavigating = next.route != null;
    if (!isNavigating && next.isLoading) return;
    if (wasNavigating == isNavigating || !mounted) return;
    if (isNavigating) {
      setState(() => _followGps = true);
      unawaited(ref.read(appSettingsProvider.notifier).setFollowGps(true));
      return;
    }
    setState(() {
      _followGps = false;
      _resetNorthToken++;
      _hasCenteredOnFirstFix = true;
    });
    _mapBearing.value = 0;
  }

  Future<void> _locateOrRecenter({
    required LatLng? marker,
    required bool navigating,
    required double zoom,
  }) async {
    if (marker == null) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Todavía no hay una posición GPS.')),
      );
      return;
    }
    if (navigating) {
      setState(() => _followGps = true);
      await ref.read(appSettingsProvider.notifier).setFollowGps(true);
      return;
    }
    if (!mounted) return;
    setState(() => _followGps = false);
    _hasCenteredOnFirstFix = true;
    _userInteracted = false;
    await _centerOn(
      marker,
      zoom: zoom.clamp(kMapMinZoom, kMapMaxZoom).toDouble(),
      bearing: 0,
      tilt: 0,
    );
  }

  Future<void> _resetNorthUp({required bool navigating}) async {
    _mapBearing.value = 0;
    _userInteracted = true;
    if (navigating) {
      setState(() => _followGps = false);
    }
    if (!_mapReady) return;
    await _mapHandle.resetNorth(resetTilt: true);
  }

  void _scheduleInitialCenter({
    required LatLng? marker,
    required bool isLive,
    required bool navigating,
    required double zoom,
  }) {
    if (!_mapReady ||
        marker == null ||
        !isLive ||
        navigating ||
        _hasCenteredOnFirstFix ||
        _userInteracted) {
      return;
    }
    _hasCenteredOnFirstFix = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _centerOn(
          marker,
          zoom: zoom.clamp(kMapMinZoom, kMapMaxZoom).toDouble(),
          bearing: 0,
          tilt: 0,
        ),
      );
    });
  }

  void _handleVoiceGuidance(NavigationGuide guide) {
    if (!ref.read(appSettingsProvider).voiceGuidanceEnabled) return;
    if (ref.read(activeRouteProvider).route == null) {
      _spokenInstruction = null;
      _spokenBand = -1;
      return;
    }
    final band = guide.distanceToManeuverM <= 80
        ? 0
        : guide.distanceToManeuverM <= 300
        ? 1
        : guide.distanceToManeuverM <= 800
        ? 2
        : -1;
    if (band < 0) return;
    final isNewInstruction = guide.instruction != _spokenInstruction;
    if (!isNewInstruction && band >= _spokenBand) return;
    _spokenInstruction = guide.instruction;
    _spokenBand = band;
    unawaited(VoiceGuidanceService.speak(guide.instruction));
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
    ref.listen<NavigationGuide>(
      navigationGuideProvider,
      (_, next) => _handleVoiceGuidance(next),
    );
    ref.listen<ActiveRouteState>(activeRouteProvider, _handleRouteTransition);
    final isLive = mode == TelemetryMode.live;
    final trail = ref.watch(activeMapTrailProvider);
    final marker = ref.watch(activeMapPositionProvider);
    final liveSnapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
    final gpsConnected = ref.watch(gpsConnectedProvider);
    final activeRouteState = ref.watch(activeRouteProvider);
    final activeRoute = activeRouteState.route;
    final progress = ref.watch(routeProgressProvider);
    final heading = ref.watch(headingReadingProvider);
    final guide = ref.watch(navigationGuideProvider);
    final initialZoom = marker == null && activeRoute == null
        ? 2.0
        : mapSettings.initialZoom;
    final speedKmh = liveSnapshot?.telemetry.speed.kmh ?? 0;
    final baseFollowZoom = speedKmh < 8
        ? 17.4
        : speedKmh < 30
        ? 16.8
        : speedKmh < 60
        ? 15.8
        : speedKmh < 90
        ? 14.9
        : 14.1;
    final followZoom = progress != null && progress.distanceToNextStepM < 130
        ? baseFollowZoom + 0.45
        : baseFollowZoom;
    final cameraBearingDeg = heading.hasHeading && heading.isReliable
        ? heading.headingDeg
        : progress?.segmentBearingDeg;
    final navigating = activeRoute != null;
    final followTilt = speedKmh < 10
        ? kNavigationCameraTilt - 6
        : speedKmh < 55
        ? kNavigationCameraTilt
        : kNavigationCameraTilt + 6;
    final lookAheadMeters = 90.0 + (speedKmh * 0.8).clamp(0.0, 80.0).toDouble();
    final followingRoute =
        _followGps &&
        mapSettings.followGps &&
        isLive &&
        navigating &&
        marker != null;

    _scheduleInitialCenter(
      marker: marker,
      isLive: isLive && gpsConnected,
      navigating: navigating,
      zoom: _freeLocationZoom(mapSettings.initialZoom),
    );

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

    final mapConfig = NavigationMapConfig(
      data: NavigationMapData(
        initialZoom: initialZoom,
        position: isLive && gpsConnected ? marker : null,
        headingDeg: liveSnapshot?.headingDeg,
        cameraBearingDeg: cameraBearingDeg,
        route: activeRoute?.polyline ?? const <LatLng>[],
        pendingRoute: progress?.remainingPolyline ?? const <LatLng>[],
        completedRoute: progress?.completedPolyline ?? const <LatLng>[],
        trail: activeRoute == null || isLive ? trail : const <LatLng>[],
        destination: activeRoute?.destination,
        styleUrl: kOpenFreeMapLibertyStyle,
        followPosition: followingRoute,
        followZoom: followZoom,
        followTilt: followTilt,
        cameraLookAheadMeters: lookAheadMeters,
        resetToNorthUp: !navigating,
        resetToken: _resetNorthToken,
      ),
      callbacks: NavigationMapCallbacks(
        onReady: _handleMapReady,
        onStyleLoadTimeout: _handleMapTimeout,
        onGesture: _handleMapGesture,
        onCameraChanged: _handleCameraChanged,
        onLongPress: widget.expanded
            ? (latLng) {
                unawaited(
                  _setCustomDestination(
                    latLng,
                    'Punto en mapa (${latLng.latitude.toStringAsFixed(3)}, ${latLng.longitude.toStringAsFixed(3)})',
                  ),
                );
              }
            : null,
      ),
      handle: _mapHandle,
      expanded: widget.expanded,
      retryToken: _mapRetry,
    );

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
                      ref.watch(navigationMapBuilderProvider)(
                        context,
                        mapConfig,
                      ),
                      if (!_mapReady && !_mapError)
                        const Positioned.fill(
                          child: IgnorePointer(child: _MapBackdrop()),
                        ),
                      if (_mapError)
                        Positioned.fill(
                          child: _MapErrorOverlay(onRetry: _retryMap),
                        ),
                      Positioned(
                        bottom: 8,
                        left: 8,
                        child: _MapCompass(
                          bearing: _mapBearing,
                          onTap: () =>
                              unawaited(_resetNorthUp(navigating: navigating)),
                        ),
                      ),
                      Positioned(
                        bottom: 4,
                        right: 6,
                        child: _MapAttribution(
                          onOpenStreetMap: () =>
                              AndroidDeviceBridge.openExternalUrl(
                                kOpenStreetMapCopyrightUrl,
                              ),
                          onOpenFreeMap: () =>
                              AndroidDeviceBridge.openExternalUrl(
                                kOpenFreeMapAttributionUrl,
                              ),
                        ),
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
                                icon: navigating && !_followGps
                                    ? Icons.navigation
                                    : _followGps
                                    ? Icons.gps_fixed
                                    : Icons.my_location,
                                tooltip: navigating
                                    ? _followGps
                                          ? 'Siguiendo ruta'
                                          : 'Recentrar en ruta'
                                    : 'Mi ubicación',
                                active: navigating && _followGps,
                                onTap: () => unawaited(
                                  _locateOrRecenter(
                                    marker: marker,
                                    navigating: navigating,
                                    zoom: navigating
                                        ? followZoom
                                        : _freeLocationZoom(
                                            mapSettings.initialZoom,
                                          ),
                                  ),
                                ),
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

class _MapCompass extends StatelessWidget {
  const _MapCompass({required this.bearing, required this.onTap});

  final ValueListenable<double> bearing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: bearing,
      builder: (context, value, _) {
        final normalized = ((value % 360) + 360) % 360;
        final isNorthUp = normalized < 0.5 || normalized > 359.5;
        final color = isNorthUp ? AdventureColors.cyan : AdventureColors.orange;
        final degreeText = isNorthUp
            ? 'N'
            : '${normalized.round().toString().padLeft(3, '0')}°';
        final label = isNorthUp
            ? 'Mapa orientado al norte. Toca para mantener el norte arriba.'
            : 'Mapa girado $degreeText. Toca para volver al norte.';

        return Semantics(
          button: true,
          label: label,
          child: Tooltip(
            message: label,
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: AdventureColors.graphite.withValues(alpha: 0.82),
                  shape: BoxShape.circle,
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size.square(50),
                      painter: _CompassDialPainter(color: color),
                    ),
                    Transform.rotate(
                      angle: -normalized * math.pi / 180,
                      child: Icon(Icons.navigation, size: 22, color: color),
                    ),
                    Positioned(
                      bottom: 4,
                      child: Text(
                        degreeText,
                        style: TextStyle(
                          color: color,
                          fontFamily: 'BarlowCondensed',
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  const _CompassDialPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, radius - 2, paint);
    for (var i = 0; i < 8; i++) {
      final angle = (i * 45 - 90) * math.pi / 180;
      final outer = Offset(
        center.dx + math.cos(angle) * (radius - 4),
        center.dy + math.sin(angle) * (radius - 4),
      );
      final inner = Offset(
        center.dx + math.cos(angle) * (radius - (i.isEven ? 10 : 7)),
        center.dy + math.sin(angle) * (radius - (i.isEven ? 10 : 7)),
      );
      canvas.drawLine(inner, outer, paint);
    }
  }

  @override
  bool shouldRepaint(_CompassDialPainter oldDelegate) =>
      oldDelegate.color != color;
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
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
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

class _MapErrorOverlay extends StatelessWidget {
  const _MapErrorOverlay({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AdventureColors.graphite.withValues(alpha: 0.94),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off,
              size: 36,
              color: AdventureColors.orange,
            ),
            const SizedBox(height: 8),
            const Text(
              'No se pudo cargar el mapa online',
              style: TextStyle(
                color: AdventureColors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Comprueba la conexión o usa un mapa descargado.',
              style: TextStyle(color: AdventureColors.muted, fontSize: 9),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('REINTENTAR'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapAttribution extends StatelessWidget {
  const _MapAttribution({
    required this.onOpenStreetMap,
    required this.onOpenFreeMap,
  });

  final VoidCallback onOpenStreetMap;
  final VoidCallback onOpenFreeMap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AdventureColors.graphite.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _attributionLink('© OpenStreetMap', onOpenStreetMap),
            const Text(
              ' · ',
              style: TextStyle(color: AdventureColors.muted, fontSize: 7),
            ),
            _attributionLink('OpenFreeMap', onOpenFreeMap),
          ],
        ),
      ),
    );
  }

  Widget _attributionLink(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Text(
        label,
        style: const TextStyle(
          color: AdventureColors.soft,
          fontSize: 7,
          decoration: TextDecoration.underline,
          decorationColor: AdventureColors.soft,
        ),
      ),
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
    ManeuverType.depart => Icons.navigation,
    ManeuverType.arrive => Icons.flag,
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
