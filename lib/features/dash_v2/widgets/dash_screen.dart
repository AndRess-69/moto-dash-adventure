import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../domain/models/trip_session.dart';
import '../../../presentation/providers/settings_providers.dart';
import '../models/dash_data.dart';
import '../theme/dash_palette.dart';
import 'dash_bottom_nav.dart';
import 'dash_cruise_bar.dart';
import 'dash_gear_indicator.dart';
import 'dash_metrics.dart';
import 'dash_speed_display.dart';
import 'dash_stats_panel.dart';
import 'dash_tachometer.dart';
import 'dash_top_bar.dart';
import 'dash_trip_panel.dart';

/// Pantalla DASH (diurna/nocturna). Sin Scaffold ni navegación propia:
/// recibe todo por parámetros y callbacks.
class DashScreen extends StatelessWidget {
  const DashScreen({
    super.key,
    required this.data,
    required this.tachProfile,
    required this.selectedStats,
    required this.selectedTab,
    required this.onTabSelected,
    this.onSettingsTap,
    this.themeMode = DashThemeMode.auto,
    this.isNightOverride,
    this.cruiseMaxKmh = 120,
    this.activityRail,
    this.panelMode = DashSidePanelMode.clean,
    this.onPanelModeChanged,
    this.trip = const TripSession.idle(),
    this.mapPanel,
    this.onTripStart,
    this.onTripPause,
    this.onTripResume,
    this.onTripFinish,
    this.onTripReset,
  }) : assert(selectedStats.length >= 1 && selectedStats.length <= 4);

  final DashData data;
  final DashTachProfile tachProfile;
  final List<DashStat> selectedStats;
  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback? onSettingsTap;
  final DashThemeMode themeMode;
  final bool? isNightOverride;
  final double cruiseMaxKmh;

  /// Tarjetas compactas de navegación/música ya conectadas a datos reales.
  final Widget? activityRail;
  final DashSidePanelMode panelMode;
  final ValueChanged<DashSidePanelMode>? onPanelModeChanged;
  final TripSession trip;
  final Widget? mapPanel;
  final VoidCallback? onTripStart;
  final VoidCallback? onTripPause;
  final VoidCallback? onTripResume;
  final VoidCallback? onTripFinish;
  final VoidCallback? onTripReset;

  @override
  Widget build(BuildContext context) {
    final p = DashPalette.resolve(
      mode: themeMode,
      now: data.time,
      isNightOverride: isNightOverride,
    );
    final sidePanel = switch (panelMode) {
      DashSidePanelMode.clean => null,
      DashSidePanelMode.trip => DashTripPanel(
        trip: trip,
        stats: selectedStats,
        data: data,
        palette: p,
        onStart: onTripStart ?? _noop,
        onPause: onTripPause ?? _noop,
        onResume: onTripResume ?? _noop,
        onFinish: onTripFinish ?? _noop,
        onReset: onTripReset ?? _noop,
      ),
      DashSidePanelMode.map =>
        mapPanel ??
            DashStatsPanel(stats: selectedStats, data: data, palette: p),
    };
    final hasSidePanel = sidePanel != null;

    return LayoutBuilder(
      builder: (context, c) {
        final s = math.min(c.maxWidth / 1440, c.maxHeight / 720);
        return DashMetrics(
          s: s,
          child: ColoredBox(
            color: p.background,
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
                      palette: p,
                      section: 'DASH',
                      onSettingsTap: onSettingsTap,
                    ),
                  ),
                  SizedBox(height: 8 * s),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: hasSidePanel ? 76 : 100,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: _MainArea(
                                        data: data,
                                        p: p,
                                        profile: tachProfile,
                                      ),
                                    ),
                                    if (activityRail != null) ...[
                                      SizedBox(height: 8 * s),
                                      SizedBox(
                                        height: 64 * s,
                                        child: activityRail,
                                      ),
                                    ],
                                    SizedBox(height: 10 * s),
                                    SizedBox(
                                      height: 74 * s,
                                      child: DashCruiseBar(
                                        cruiseKmh: data.cruiseKmh,
                                        maxKmh: cruiseMaxKmh,
                                        palette: p,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (onPanelModeChanged != null)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: _DashPanelModeSwitcher(
                                    mode: panelMode,
                                    palette: p,
                                    onChanged: onPanelModeChanged!,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (hasSidePanel) ...[
                          SizedBox(width: 20 * s),
                          Expanded(flex: 24, child: sidePanel),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: 10 * s),
                  SizedBox(
                    height: 64 * s,
                    child: DashBottomNav(
                      selectedIndex: selectedTab,
                      onSelected: onTabSelected,
                      palette: p,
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

void _noop() {}

class _DashPanelModeSwitcher extends StatelessWidget {
  const _DashPanelModeSwitcher({
    required this.mode,
    required this.palette,
    required this.onChanged,
  });

  final DashSidePanelMode mode;
  final DashPalette palette;
  final ValueChanged<DashSidePanelMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    return Material(
      color: palette.panel.withValues(alpha: 0.88),
      shape: const CircleBorder(),
      child: SizedBox(
        width: m.u(38),
        height: m.u(38),
        child: PopupMenuButton<DashSidePanelMode>(
          tooltip: 'Panel DASH',
          padding: EdgeInsets.zero,
          icon: Icon(
            Icons.view_sidebar_outlined,
            color: palette.textPrimary,
            size: m.u(21),
          ),
          onSelected: onChanged,
          itemBuilder: (context) => [
            for (final option in DashSidePanelMode.values)
              CheckedPopupMenuItem<DashSidePanelMode>(
                value: option,
                checked: option == mode,
                child: Text(_panelModeLabel(option)),
              ),
          ],
        ),
      ),
    );
  }
}

String _panelModeLabel(DashSidePanelMode mode) => switch (mode) {
  DashSidePanelMode.clean => 'LIMPIO',
  DashSidePanelMode.trip => 'TRIP',
  DashSidePanelMode.map => 'MAPA',
};

class _MainArea extends StatelessWidget {
  const _MainArea({required this.data, required this.p, required this.profile});

  final DashData data;
  final DashPalette p;
  final DashTachProfile profile;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        return Stack(
          children: [
            Positioned(
              left: c.maxWidth * 0.08,
              right: c.maxWidth * 0.04,
              top: 0,
              bottom: 0,
              child: DashTachometer(
                key: const Key('dash-rpm-value'),
                rpm: data.rpm,
                profile: profile,
                palette: p,
                available: data.rpmAvailable,
                estimated: data.rpmEstimated,
              ),
            ),
            Align(
              alignment: const Alignment(0.20, 0.20),
              child: DashSpeedDisplay(
                speedKmh: data.speedKmh,
                palette: p,
                available: data.gpsActive,
              ),
            ),
            Align(
              alignment: const Alignment(0.77, 0.22),
              child: DashGearIndicator(
                gear: data.gear,
                label: data.gearLabel,
                palette: p,
                available: data.gpsActive,
              ),
            ),
          ],
        );
      },
    );
  }
}
