import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/policies/gps_policies.dart';
import '../../data/device/android_device_bridge.dart';
import '../../core/theme/adventure_colors.dart';
import '../../data/device/osm_routing_service.dart';
import '../../features/dash_v2/dash_v2.dart';
import '../../features/ai_assistant/ai_assistant.dart';
import '../providers/dash_v2_providers.dart';
import '../providers/dashboard_providers.dart';
import '../providers/media_player_provider.dart';
import '../providers/notification_providers.dart';
import '../providers/settings_providers.dart';
import '../providers/trip_providers.dart';
import '../widgets/adventure_panel.dart';
import '../widgets/multimedia_panel.dart';
import '../widgets/navigation_panel.dart';
import '../widgets/notifications_panel.dart';
import '../widgets/settings_sheet.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key, this.initialPage = 0});

  /// Permite abrir una pantalla concreta en pruebas visuales.
  /// La aplicación normal siempre inicia en DASH (índice 0).
  final int initialPage;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  static const _pageLabels = ['DASH', 'MAPA', 'MEDIA'];

  late final PageController _pageController;
  late final StateController<NovaNavigationHandler?> _navigationNotifier;
  late int _pageIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageIndex = widget.initialPage.clamp(0, _pageLabels.length - 1).toInt();
    _pageController = PageController(initialPage: _pageIndex);
    _navigationNotifier = ref.read(novaNavigationHandlerProvider.notifier);
    unawaited(
      ref
          .read(whatsappMessageReaderProvider)
          .syncWithSetting(
            ref.read(appSettingsProvider).novaWhatsappReadingEnabled,
          ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _navigationNotifier.state = _NovaNavigationHandler(_goToPage);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final tracker = ref.read(liveGpsTrackerProvider);
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(tracker.restartAfterResume());
        ref.invalidate(notificationAccessProvider);
        ref.invalidate(speechPermissionProvider);
        unawaited(
          ref.read(speechRecognitionProvider.notifier).refreshPermission(),
        );
        unawaited(
          ref
              .read(whatsappMessageReaderProvider)
              .syncWithSetting(
                ref.read(appSettingsProvider).novaWhatsappReadingEnabled,
              ),
        );
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(ref.read(manualTripProvider.notifier).pause());
        unawaited(ref.read(speechRecognitionProvider.notifier).cancel());
        tracker.markInterrupted();
        break;
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _goToPage(int target) {
    final next = target.clamp(0, _pageLabels.length - 1).toInt();
    if (next == _pageIndex) return;
    _pageController.animateToPage(
      next,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const SettingsSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uiScale = ref.watch(appSettingsProvider.select((s) => s.uiScale));
    final data = ref.watch(dashDataProvider);
    final stats = ref.watch(dashSelectedStatsProvider);
    final tachProfile = ref.watch(dashTachProfileProvider);
    final themeMode = ref.watch(dashThemeModeProvider);
    final dayPalette = ref.watch(dashPaletteProvider);
    final routeActive = ref.watch(activeRouteProvider).route != null;
    final media = ref.watch(mediaPlayerProvider);
    final showActivity = routeActive || media.connected;
    final panelMode = ref.watch(
      appSettingsProvider.select((settings) => settings.dashSidePanelMode),
    );
    final trip = ref.watch(manualTripProvider);
    final tripController = ref.read(manualTripProvider.notifier);

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(uiScale)),
      child: Scaffold(
        backgroundColor: dayPalette.background,
        body: SafeArea(
          child: Stack(
            children: [
              PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() => _pageIndex = index);
                },
                children: [
                  DashScreen(
                    data: data,
                    tachProfile: tachProfile,
                    selectedStats: stats,
                    selectedTab: 0,
                    onTabSelected: _goToPage,
                    onSettingsTap: _openSettings,
                    themeMode: themeMode,
                    activityRail: showActivity
                        ? _DashActivityRail(
                            onOpenMap: () => _goToPage(1),
                            onOpenMedia: () => _goToPage(2),
                          )
                        : null,
                    panelMode: panelMode,
                    onPanelModeChanged: (mode) => unawaited(
                      ref
                          .read(appSettingsProvider.notifier)
                          .setDashSidePanelMode(mode),
                    ),
                    trip: trip,
                    mapPanel: const NavigationPanel(showManeuver: false),
                    onTripStart: () => unawaited(tripController.start()),
                    onTripPause: () => unawaited(tripController.pause()),
                    onTripResume: () => unawaited(tripController.resume()),
                    onTripFinish: () => unawaited(tripController.finish()),
                    onTripReset: () => unawaited(tripController.resetTrip()),
                  ),
                  _DashShellPage(
                    data: data,
                    palette: DashPalette.night,
                    section: 'MAPA',
                    selectedIndex: 1,
                    onSelected: _goToPage,
                    onSettingsTap: _openSettings,
                    child: const _MapPage(),
                  ),
                  _DashShellPage(
                    data: data,
                    palette: DashPalette.night,
                    section: 'MEDIA',
                    selectedIndex: 2,
                    onSelected: _goToPage,
                    onSettingsTap: _openSettings,
                    child: const _MediaPage(),
                  ),
                ],
              ),
              const NovaOverlay(),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashShellPage extends StatelessWidget {
  const _DashShellPage({
    required this.data,
    required this.palette,
    required this.section,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
    this.onSettingsTap,
  });

  final DashData data;
  final DashPalette palette;
  final String section;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback? onSettingsTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final s = math.min(
          constraints.maxWidth / 1440,
          constraints.maxHeight / 720,
        );
        return DashMetrics(
          s: s,
          child: ColoredBox(
            color: palette.background,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 28 * s,
                vertical: 10 * s,
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 72 * s,
                    child: DashTopBar(
                      data: data,
                      palette: palette,
                      section: section,
                      onSettingsTap: onSettingsTap,
                    ),
                  ),
                  SizedBox(height: 8 * s),
                  Expanded(child: child),
                  SizedBox(height: 10 * s),
                  SizedBox(
                    height: 64 * s,
                    child: DashBottomNav(
                      selectedIndex: selectedIndex,
                      onSelected: onSelected,
                      palette: palette,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DashActivityRail extends ConsumerWidget {
  const _DashActivityRail({required this.onOpenMap, required this.onOpenMedia});

  final VoidCallback onOpenMap;
  final VoidCallback onOpenMedia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = DashMetrics.of(context);
    final palette = ref.watch(dashPaletteProvider);
    final route = ref.watch(activeRouteProvider);
    final guide = ref.watch(navigationGuideProvider);
    final player = ref.watch(mediaPlayerProvider);
    final controller = ref.read(mediaPlayerProvider.notifier);

    final cards = <Widget>[];
    if (route.route != null) {
      cards.add(
        Expanded(
          child: _DashRailCard(
            palette: palette,
            icon: Icons.navigation,
            title: guide.instruction,
            subtitle: route.route!.destinationLabel,
            trailing: '${guide.distanceToManeuverM.round()} m',
            onTap: onOpenMap,
          ),
        ),
      );
    }
    if (player.connected) {
      if (cards.isNotEmpty) cards.add(SizedBox(width: m.u(8)));
      cards.add(
        Expanded(
          child: _DashRailCard(
            palette: palette,
            icon: player.playing ? Icons.pause : Icons.play_arrow,
            title: player.track.title,
            subtitle: player.track.artist,
            onTap: onOpenMedia,
            onIconTap: controller.togglePlay,
          ),
        ),
      );
    }
    return Row(children: cards);
  }
}

class _DashRailCard extends StatelessWidget {
  const _DashRailCard({
    required this.palette,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.onIconTap,
  });

  final DashPalette palette;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback onTap;
  final VoidCallback? onIconTap;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    return Material(
      color: palette.panel,
      borderRadius: BorderRadius.circular(m.u(18)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(m.u(18)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: m.u(12)),
          child: Row(
            children: [
              GestureDetector(
                onTap: onIconTap,
                behavior: HitTestBehavior.opaque,
                child: Icon(icon, color: palette.accent, size: m.u(30)),
              ),
              SizedBox(width: m.u(10)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: m.u(20),
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: m.u(15),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: m.u(20),
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapPage extends StatelessWidget {
  const _MapPage();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = constraints.maxWidth < 700 ? 5.0 : 12.0;
        if (constraints.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(
                child: NavigationPanel(expanded: true, showManeuver: false),
              ),
              SizedBox(height: gap),
              const SizedBox(height: 112, child: _MapSidePanel()),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(
              flex: 74,
              child: NavigationPanel(expanded: true, showManeuver: false),
            ),
            SizedBox(width: gap),
            const Expanded(flex: 26, child: _MapSidePanel()),
          ],
        );
      },
    );
  }
}

class _RoutePlan {
  const _RoutePlan({
    required this.destination,
    this.stops = const [],
    this.preview,
  });

  final PlaceSearchResult destination;
  final List<RouteWaypoint> stops;
  final ActiveNavigationRoute? preview;

  _RoutePlan copyWith({
    PlaceSearchResult? destination,
    List<RouteWaypoint>? stops,
    ActiveNavigationRoute? preview,
    bool clearPreview = false,
  }) => _RoutePlan(
    destination: destination ?? this.destination,
    stops: stops ?? this.stops,
    preview: clearPreview ? null : (preview ?? this.preview),
  );
}

class _MapSidePanel extends ConsumerStatefulWidget {
  const _MapSidePanel();
  @override
  ConsumerState<_MapSidePanel> createState() => _MapSidePanelState();
}

class _MapSidePanelState extends ConsumerState<_MapSidePanel> {
  _RoutePlan? _plan;
  bool _loadingPreview = false;
  String? _planError;
  int _previewRequestId = 0;

  Future<void> _openSearch({String preset = ''}) async {
    final snapshot = ref.read(liveGpsSnapshotProvider).asData?.value;
    final near = snapshot?.currentLatLng;
    final service = ref.read(osmRoutingServiceProvider);
    final selected = await showDialog<PlaceSearchResult>(
      context: context,
      builder: (_) =>
          _MapDestinationDialog(service: service, near: near, preset: preset),
    );
    if (selected == null || !mounted) return;
    _previewRequestId++;
    setState(() {
      _plan = _RoutePlan(
        destination: selected,
        stops: _plan?.stops ?? const [],
      );
      _planError = null;
    });
    await _refreshPreview();
  }

  Future<void> _addStop() async {
    final snapshot = ref.read(liveGpsSnapshotProvider).asData?.value;
    final near = snapshot?.currentLatLng;
    final service = ref.read(osmRoutingServiceProvider);
    final selected = await showDialog<PlaceSearchResult>(
      context: context,
      builder: (_) => _MapDestinationDialog(
        service: service,
        near: near,
        preset: '',
        title: 'Añadir parada',
      ),
    );
    if (selected == null || !mounted || _plan == null) return;
    _previewRequestId++;
    setState(() {
      _plan = _plan!.copyWith(
        stops: [
          ..._plan!.stops,
          RouteWaypoint(location: selected.location, label: selected.name),
        ],
        clearPreview: true,
      );
      _planError = null;
    });
    await _refreshPreview();
  }

  Future<void> _refreshPreview() async {
    final plan = _plan;
    if (plan == null) return;
    final requestId = ++_previewRequestId;
    final snapshot = ref.read(liveGpsSnapshotProvider).asData?.value;
    final gpsReady =
        snapshot?.currentLatLng != null &&
        ref.read(gpsConnectedProvider) &&
        GpsPolicies.isFresh(snapshot?.lastPositionAge);
    if (!gpsReady) {
      _previewRequestId++;
      setState(() {
        _planError = 'Se necesita GPS válido para calcular distancia y ruta.';
        _loadingPreview = false;
      });
      return;
    }
    setState(() {
      _loadingPreview = true;
      _planError = null;
    });
    try {
      final route = await ref
          .read(osmRoutingServiceProvider)
          .fetchRoute(
            snapshot!.currentLatLng!,
            plan.destination.location,
            destinationLabel: plan.destination.name,
            destinationSubtitle: plan.destination.subtitle,
            stops: plan.stops,
          );
      if (!mounted || requestId != _previewRequestId || _plan != plan) {
        return;
      }
      setState(() {
        _plan = _plan?.copyWith(preview: route);
        _loadingPreview = false;
      });
    } catch (error) {
      if (!mounted || requestId != _previewRequestId) return;
      setState(() {
        _loadingPreview = false;
        _planError = 'No se pudo calcular la ruta: $error';
      });
    }
  }

  Future<void> _startRoute() async {
    final plan = _plan;
    if (plan == null) return;
    await ref
        .read(activeRouteProvider.notifier)
        .setDestination(
          plan.destination.location,
          plan.destination.name,
          subtitle: plan.destination.subtitle,
          stops: plan.stops,
        );
    if (!mounted) return;
    final state = ref.read(activeRouteProvider);
    if (state.route != null) {
      _previewRequestId++;
      setState(() {
        _plan = null;
        _planError = null;
      });
    } else if (state.error != null) {
      setState(() => _planError = state.error);
    }
  }

  void _cancelPlan() {
    _previewRequestId++;
    setState(() {
      _plan = null;
      _planError = null;
      _loadingPreview = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final routeState = ref.watch(activeRouteProvider);
    final guide = ref.watch(navigationGuideProvider);
    final gpsValid = ref.watch(gpsConnectedProvider);
    final plan = _plan;
    final route = routeState.route;
    return AdventurePanel(
      title: 'BUSCAR LUGAR O DESTINO',
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (context, c) {
          final compact = c.maxHeight < 250 || c.maxWidth < 180;
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MapSearchAction(
                        label: 'Buscar',
                        icon: Icons.search,
                        onTap: _openSearch,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _MapSearchAction(
                        label: 'Parada',
                        icon: Icons.add_location_alt_outlined,
                        onTap: plan == null
                            ? () => _openSearch(preset: '')
                            : _addStop,
                      ),
                    ),
                  ],
                ),
                if (_loadingPreview)
                  const LinearProgressIndicator(minHeight: 2),
                if (plan != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    plan.destination.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdventureColors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _planDistanceLabel(plan),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdventureColors.cyan,
                      fontSize: 9,
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: _cancelPlan,
                          child: const Text('CANCELAR'),
                        ),
                      ),
                      Expanded(
                        child: FilledButton(
                          onPressed: routeState.isLoading ? null : _startRoute,
                          child: const Text('INICIAR'),
                        ),
                      ),
                    ],
                  ),
                ] else if (route != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    route.destinationLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdventureColors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    gpsValid
                        ? '${guide.instruction} · ${_formatMeters(guide.distanceToManeuverM)}'
                        : 'Ruta activa · Sin GPS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdventureColors.muted,
                      fontSize: 9,
                    ),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Sin ruta activa',
                      style: TextStyle(
                        color: AdventureColors.muted,
                        fontSize: 9,
                      ),
                    ),
                  ),
                if (_planError != null)
                  Text(
                    _planError!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdventureColors.orange,
                      fontSize: 8,
                    ),
                  ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MapSearchAction(
                label:
                    plan?.destination.name ??
                    route?.destinationLabel ??
                    'Buscar lugar o destino',
                icon: Icons.search,
                onTap: _openSearch,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: plan == null ? null : _addStop,
                icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                label: Text(
                  plan == null
                      ? 'Añadir parada'
                      : 'Añadir parada (${plan.stops.length})',
                ),
              ),
              if (_loadingPreview || routeState.isLoading) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(minHeight: 2),
              ],
              if (_planError != null || routeState.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _planError ?? routeState.error!,
                  style: const TextStyle(
                    color: AdventureColors.orange,
                    fontSize: 10,
                  ),
                ),
              ],
              if (plan != null) ...[
                const SizedBox(height: 10),
                Text(
                  plan.destination.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AdventureColors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (plan.destination.subtitle.isNotEmpty)
                  Text(
                    plan.destination.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdventureColors.muted,
                      fontSize: 10,
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  _planDistanceLabel(plan),
                  style: const TextStyle(
                    color: AdventureColors.cyan,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (plan.stops.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (var i = 0; i < plan.stops.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${i + 1}. ${plan.stops[i].label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AdventureColors.white,
                                fontSize: 10,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() {
                                _plan = plan.copyWith(
                                  stops: [...plan.stops]..removeAt(i),
                                  clearPreview: true,
                                );
                              });
                              unawaited(_refreshPreview());
                            },
                            icon: const Icon(Icons.close, size: 14),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                ],
                const Spacer(),
                FilledButton.icon(
                  onPressed: routeState.isLoading ? null : _startRoute,
                  icon: const Icon(Icons.navigation),
                  label: const Text('INICIAR RECORRIDO'),
                ),
                TextButton(
                  onPressed: _cancelPlan,
                  child: const Text('CANCELAR'),
                ),
              ] else if (route != null && gpsValid) ...[
                const SizedBox(height: 10),
                Expanded(
                  child: ManeuverSummaryCard(
                    guide: guide,
                    compact: true,
                    vertical: true,
                    bare: true,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final destination = route.destination;
                    final opened = await AndroidDeviceBridge.openWazeNavigation(
                      destination.latitude,
                      destination.longitude,
                    );
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'No se pudo abrir Waze. Comprueba que esté instalado.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: const Text('ABRIR EN WAZE'),
                ),
                TextButton.icon(
                  onPressed: () =>
                      ref.read(activeRouteProvider.notifier).clearRoute(),
                  icon: const Icon(Icons.close, size: 14),
                  label: const Text('Finalizar ruta'),
                ),
              ] else ...[
                const Spacer(),
                Text(
                  route != null ? 'Ruta activa · Sin GPS' : 'Sin ruta activa',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AdventureColors.muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _planDistanceLabel(_RoutePlan plan) {
    final preview = plan.preview;
    if (preview == null) {
      return _loadingPreview
          ? 'Calculando ruta por carretera...'
          : 'Selecciona destino para ver distancia y tiempo';
    }
    final km = preview.totalDistanceKm.toStringAsFixed(1);
    final mins = preview.estimatedDuration.inMinutes;
    return '$km km · ${mins <= 0 ? '<1 min' : '$mins min'} por carretera';
  }

  String _formatMeters(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}

class _MapDestinationDialog extends StatefulWidget {
  const _MapDestinationDialog({
    required this.service,
    required this.near,
    required this.preset,
    this.title = 'Buscar lugar o parada',
  });
  final OsmRoutingService service;
  final LatLng? near;
  final String preset;
  final String title;
  @override
  State<_MapDestinationDialog> createState() => _MapDestinationDialogState();
}

class _MapDestinationDialogState extends State<_MapDestinationDialog> {
  late final TextEditingController controller;
  List<PlaceSearchResult> results = const [];
  bool loading = false;
  String? error;
  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: widget.preset);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> search() async {
    if (controller.text.trim().isEmpty) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final value = await widget.service.searchDestination(
        controller.text,
        near: widget.near,
      );
      if (mounted) {
        setState(() {
          results = value;
          loading = false;
          if (value.isEmpty) error = 'Sin resultados';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Error de búsqueda: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AdventureColors.graphiteLight,
    title: Text(
      widget.title,
      style: const TextStyle(color: AdventureColors.white),
    ),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            onSubmitted: (_) => search(),
            style: const TextStyle(color: AdventureColors.white),
            decoration: const InputDecoration(
              hintText: 'Destino, gasolinera, taller...',
            ),
          ),
          const SizedBox(height: 8),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            Text(error!, style: const TextStyle(color: AdventureColors.orange)),
          SizedBox(
            height: 220,
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (_, i) {
                final item = results[i];
                return ListTile(
                  title: Text(
                    item.name,
                    style: const TextStyle(color: AdventureColors.white),
                  ),
                  subtitle: Text(
                    item.subtitle,
                    style: const TextStyle(color: AdventureColors.muted),
                  ),
                  onTap: () => Navigator.pop(context, item),
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('CERRAR'),
      ),
      FilledButton(
        onPressed: loading ? null : search,
        child: const Text('BUSCAR'),
      ),
    ],
  );
}

class _MapSearchAction extends StatelessWidget {
  const _MapSearchAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 17),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    style: OutlinedButton.styleFrom(
      foregroundColor: AdventureColors.cyan,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      side: BorderSide(color: AdventureColors.cyan.withValues(alpha: .35)),
    ),
  );
}

class _MediaPage extends StatelessWidget {
  const _MediaPage();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = constraints.maxWidth < 700 ? 6.0 : 10.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(child: MultimediaPanel(expanded: true)),
            SizedBox(width: gap),
            const Expanded(child: NotificationsPanel()),
          ],
        );
      },
    );
  }
}

class _NovaNavigationHandler extends NovaNavigationHandler {
  const _NovaNavigationHandler(this._openPage);

  final void Function(int page) _openPage;

  @override
  void openPage(NovaPage page) {
    switch (page) {
      case NovaPage.dash:
        _openPage(0);
      case NovaPage.map:
        _openPage(1);
      case NovaPage.media:
        _openPage(2);
    }
  }
}
