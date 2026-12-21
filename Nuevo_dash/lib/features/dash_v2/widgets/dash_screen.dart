import 'dart:math' as math;
import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    final p = DashPalette.resolve(
      mode: themeMode,
      now: data.time,
      isNightOverride: isNightOverride,
    );

    return LayoutBuilder(builder: (context, c) {
      final s = math.min(c.maxWidth / 1440, c.maxHeight / 720);
      return DashMetrics(
        s: s,
        child: ColoredBox(
          color: p.background,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 28 * s, vertical: 10 * s),
            child: Column(
              children: [
                SizedBox(
                  height: 72 * s,
                  child: DashTopBar(
                      data: data, palette: p, onSettingsTap: onSettingsTap),
                ),
                SizedBox(height: 8 * s),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 76,
                        child: Column(
                          children: [
                            Expanded(
                                child: _MainArea(
                                    data: data, p: p, profile: tachProfile)),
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
                      SizedBox(width: 20 * s),
                      Expanded(
                        flex: 24,
                        child: DashStatsPanel(
                            stats: selectedStats, data: data, palette: p),
                      ),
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
    });
  }
}

class _MainArea extends StatelessWidget {
  const _MainArea(
      {required this.data, required this.p, required this.profile});

  final DashData data;
  final DashPalette p;
  final DashTachProfile profile;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      return Stack(
        children: [
          Positioned(
            left: c.maxWidth * 0.08,
            right: c.maxWidth * 0.04,
            top: 0,
            bottom: 0,
            child: DashTachometer(rpm: data.rpm, profile: profile, palette: p),
          ),
          Align(
            alignment: const Alignment(0.20, 0.20),
            child: DashSpeedDisplay(speedKmh: data.speedKmh, palette: p),
          ),
          Align(
            alignment: const Alignment(0.77, 0.22),
            child: DashGearIndicator(
                gear: data.gear, label: data.gearLabel, palette: p),
          ),
        ],
      );
    });
  }
}
