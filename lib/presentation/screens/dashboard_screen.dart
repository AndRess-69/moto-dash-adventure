import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/policies/gps_policies.dart';
import '../../core/theme/adventure_colors.dart';
import '../../data/device/osm_routing_service.dart';
import '../providers/dashboard_providers.dart';
import '../providers/settings_providers.dart';
import '../widgets/adventure_panel.dart';
import '../widgets/instrument_cluster.dart';
import '../widgets/multimedia_panel.dart';
import '../widgets/navigation_panel.dart';
import '../widgets/notifications_panel.dart';
import '../widgets/top_status_bar.dart';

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
  late int _pageIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageIndex = widget.initialPage.clamp(0, _pageLabels.length - 1).toInt();
    _pageController = PageController(initialPage: _pageIndex);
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
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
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

  @override
  Widget build(BuildContext context) {
    final uiScale = ref.watch(appSettingsProvider.select((s) => s.uiScale));
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(uiScale)),
      child: Scaffold(
        body: CustomPaint(
          painter: _CarbonBackgroundPainter(),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final metrics = _DashboardMetrics.from(constraints.biggest);
                return Padding(
                  padding: EdgeInsets.all(metrics.pagePadding),
                  child: Column(
                    children: [
                      SizedBox(
                        height: metrics.topBarHeight,
                        child: TopStatusBar(
                          compact: metrics.compactHeight,
                          section: _pageLabels[_pageIndex],
                        ),
                      ),
                      SizedBox(height: metrics.gap),
                      Expanded(
                        child: PageView(
                          controller: _pageController,
                          onPageChanged: (index) {
                            setState(() => _pageIndex = index);
                          },
                          children: [
                            const InstrumentCluster(),
                            _MapPage(metrics: metrics),
                            const _MediaPage(),
                          ],
                        ),
                      ),
                      SizedBox(height: metrics.gap),
                      _PageSelector(
                        index: _pageIndex,
                        labels: _pageLabels,
                        onSelect: _goToPage,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PageSelector extends StatelessWidget {
  const _PageSelector({
    required this.index,
    required this.labels,
    required this.onSelect,
  });
  final int index;
  final List<String> labels;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List.generate(
      labels.length,
      (i) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: OutlinedButton(
          onPressed: () => onSelect(i),
          style: OutlinedButton.styleFrom(
            backgroundColor: i == index
                ? AdventureColors.greenDark
                : AdventureColors.graphiteLight,
            foregroundColor: i == index
                ? AdventureColors.cyan
                : AdventureColors.soft,
            side: BorderSide(
              color: i == index
                  ? AdventureColors.cyan
                  : AdventureColors.muted.withValues(alpha: .3),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
            minimumSize: const Size(80, 38),
          ),
          child: Text(
            labels[i],
            style: const TextStyle(
              fontFamily: 'BarlowCondensed',
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
      ),
    ),
  );
}

class _CarbonBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0A0A0A)
      ..strokeWidth = 3;
    for (var x = -size.height; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DashboardMetrics {
  const _DashboardMetrics({
    required this.width,
    required this.height,
    required this.pagePadding,
    required this.gap,
    required this.topBarHeight,
    required this.compactHeight,
    required this.isNarrow,
  });

  factory _DashboardMetrics.from(Size size) {
    final width = size.width;
    final height = size.height;
    final shortHeight = height < 520;
    final veryShortHeight = height < 400;

    return _DashboardMetrics(
      width: width,
      height: height,
      pagePadding: veryShortHeight ? 4 : (shortHeight ? 6 : 16),
      gap: veryShortHeight ? 3 : (shortHeight ? 5 : 12),
      topBarHeight: veryShortHeight ? 40 : (shortHeight ? 48 : 56),
      compactHeight: shortHeight,
      isNarrow: width < 700,
    );
  }

  final double width;
  final double height;
  final double pagePadding;
  final double gap;
  final double topBarHeight;
  final bool compactHeight;
  final bool isNarrow;
}

class _MapPage extends StatelessWidget {
  const _MapPage({required this.metrics});
  final _DashboardMetrics metrics;
  @override
  Widget build(BuildContext context) {
    if (metrics.isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Expanded(
            child: NavigationPanel(expanded: true, showManeuver: false),
          ),
          const SizedBox(height: 5),
          SizedBox(height: 112, child: _MapSidePanel()),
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
        SizedBox(width: metrics.gap),
        const Expanded(flex: 26, child: _MapSidePanel()),
      ],
    );
  }
}

class _MapSidePanel extends ConsumerWidget {
  const _MapSidePanel();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routeState = ref.watch(activeRouteProvider);
    final guide = ref.watch(navigationGuideProvider);
    final gpsValid = ref.watch(gpsConnectedProvider);
    return AdventurePanel(
      title: 'DESTINO Y PARADAS',
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (context, c) {
          final compact = c.maxHeight < 250 || c.maxWidth < 180;
          if (compact) {
            return Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _MapSearchAction(
                          label: 'Destino',
                          icon: Icons.search,
                          onTap: () => _openMapSearch(context, ref, preset: ''),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _MapSearchAction(
                          label: 'Paradas',
                          icon: Icons.local_gas_station_outlined,
                          onTap: () => _openMapSearch(
                            context,
                            ref,
                            preset: 'gasolinera',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (routeState.route != null && gpsValid)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '${guide.instruction} · ${guide.distanceToManeuverM.round()} m',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdventureColors.white,
                        fontSize: 9,
                      ),
                    ),
                  ),
                if (routeState.route != null && !gpsValid)
                  const Text(
                    'Ruta activa · Sin GPS',
                    style: TextStyle(
                      color: AdventureColors.orange,
                      fontSize: 8,
                    ),
                  ),
                if (routeState.route == null)
                  const Text(
                    'Sin ruta activa',
                    style: TextStyle(color: AdventureColors.muted, fontSize: 8),
                  ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MapSearchAction(
                label: routeState.route?.destinationLabel ?? 'Buscar destino',
                icon: Icons.search,
                onTap: () => _openMapSearch(context, ref, preset: ''),
              ),
              const SizedBox(height: 8),
              _MapSearchAction(
                label: 'Buscar paradas',
                icon: Icons.local_gas_station_outlined,
                onTap: () => _openMapSearch(context, ref, preset: 'gasolinera'),
              ),
              if (routeState.isLoading) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(minHeight: 2),
              ],
              if (routeState.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  routeState.error!,
                  style: const TextStyle(
                    color: AdventureColors.orange,
                    fontSize: 9,
                  ),
                ),
              ],
              if (routeState.route != null && gpsValid) ...[
                const SizedBox(height: 12),
                Expanded(
                  child: ManeuverSummaryCard(
                    guide: guide,
                    compact: true,
                    vertical: true,
                    bare: true,
                  ),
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
                  routeState.route != null
                      ? 'Ruta activa · Sin GPS'
                      : 'Sin ruta activa',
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
}

Future<void> _openMapSearch(
  BuildContext context,
  WidgetRef ref, {
  required String preset,
}) async {
  final snapshot = ref.read(liveGpsSnapshotProvider).asData?.value;
  if (snapshot?.currentLatLng == null ||
      !ref.read(gpsConnectedProvider) ||
      !GpsPolicies.isFresh(snapshot?.lastPositionAge)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Se necesita GPS válido para calcular una ruta.'),
      ),
    );
    return;
  }
  final service = ref.read(osmRoutingServiceProvider);
  final selected = await showDialog<PlaceSearchResult>(
    context: context,
    builder: (_) => _MapDestinationDialog(
      service: service,
      near: snapshot!.currentLatLng!,
      preset: preset,
    ),
  );
  if (selected != null && context.mounted) {
    await ref
        .read(activeRouteProvider.notifier)
        .setDestination(selected.location, selected.name);
  }
}

class _MapDestinationDialog extends StatefulWidget {
  const _MapDestinationDialog({
    required this.service,
    required this.near,
    required this.preset,
  });
  final OsmRoutingService service;
  final LatLng near;
  final String preset;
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
    title: const Text(
      'Buscar lugar o parada',
      style: TextStyle(color: AdventureColors.white),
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
