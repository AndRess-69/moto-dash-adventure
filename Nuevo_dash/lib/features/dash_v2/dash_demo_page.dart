import 'package:flutter/material.dart';
import 'dash_v2.dart';

/// Pantalla de prueba con datos de ejemplo (borrar al integrar).
/// Uso: Navigator.push(context, MaterialPageRoute(builder: (_) => const DashDemoPage()));
class DashDemoPage extends StatefulWidget {
  const DashDemoPage({super.key});
  @override
  State<DashDemoPage> createState() => _DashDemoPageState();
}

class _DashDemoPageState extends State<DashDemoPage> {
  DashThemeMode _mode = DashThemeMode.night;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DashScreen(
        data: DashData(
          speedKmh: 65,
          gear: 3,
          rpm: 7500,
          distanceKm: 12.4,
          avgSpeedKmh: 78,
          maxSpeedKmh: 112,
          elapsed: const Duration(minutes: 9, seconds: 43),
          time: DateTime(2025, 1, 1, 14, 35),
          cruiseKmh: 75,
          gpsActive: true,
          gpsAccuracyM: 4,
          bluetoothOn: true,
          batteryPercent: 85,
          dotsLeftActive: 5,
          dotsRightActive: 2,
        ),
        tachProfile: const DashTachProfile(),
        selectedStats: const [DashStat.distance, DashStat.average, DashStat.time],
        selectedTab: _tab,
        onTabSelected: (i) => setState(() => _tab = i),
        themeMode: _mode,
        onSettingsTap: () => setState(() => _mode = _mode == DashThemeMode.night
            ? DashThemeMode.day
            : DashThemeMode.night),
      ),
    );
  }
}
