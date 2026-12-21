import 'package:flutter/material.dart';
import '../models/dash_data.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';

class DashTopBar extends StatelessWidget {
  const DashTopBar({
    super.key,
    required this.data,
    required this.palette,
    this.section = 'DASH',
    this.onSettingsTap,
  });

  final DashData data;
  final DashPalette palette;
  final String section;
  final VoidCallback? onSettingsTap;

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final t = TextStyle(
      color: palette.textPrimary,
      fontSize: m.u(24),
      fontWeight: FontWeight.w700,
      fontStyle: FontStyle.italic,
    );
    final gps = !data.gpsActive
        ? 'GPS SIN SEÑAL'
        : data.gpsAccuracyM == null
        ? 'GPS ACTIVO'
        : 'GPS ACTIVO (${data.gpsAccuracyM!.round()} m)';
    final btLabel = !data.bluetoothOn
        ? 'BT OFF'
        : data.bluetoothAudioConnected
        ? 'BT AUDIO'
        : 'BT ON';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.panel.withAlpha(palette.isNight ? 120 : 200),
        borderRadius: BorderRadius.circular(m.u(26)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: m.u(16)),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: m.u(20),
                      vertical: m.u(6),
                    ),
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(m.u(12)),
                    ),
                    child: Text(
                      section,
                      style: t.copyWith(color: palette.onAccent),
                    ),
                  ),
                  SizedBox(width: m.u(18)),
                  Icon(
                    Icons.location_on,
                    color: data.gpsActive
                        ? palette.textPrimary
                        : palette.inactive,
                    size: m.u(30),
                  ),
                  SizedBox(width: m.u(6)),
                  Flexible(
                    child: Text(
                      gps,
                      overflow: TextOverflow.ellipsis,
                      style: t.copyWith(fontSize: m.u(22)),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: m.u(16)),
            Text(
              '${_two(data.time.hour)}:${_two(data.time.minute)}',
              style: t.copyWith(fontSize: m.u(40), fontWeight: FontWeight.w800),
            ),
            SizedBox(width: m.u(26)),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    data.bluetoothAudioConnected
                        ? Icons.headphones
                        : Icons.bluetooth,
                    color: data.bluetoothOn
                        ? palette.textPrimary
                        : palette.inactive,
                    size: m.u(32),
                  ),
                  SizedBox(width: m.u(6)),
                  Text(btLabel, style: t.copyWith(fontSize: m.u(22))),
                  SizedBox(width: m.u(26)),
                  Icon(
                    Icons.battery_full,
                    color: palette.textPrimary,
                    size: m.u(32),
                  ),
                  SizedBox(width: m.u(6)),
                  Text(
                    data.batteryPercent == null
                        ? '--%'
                        : '${data.batteryPercent}%',
                    style: t.copyWith(fontSize: m.u(22)),
                  ),
                  SizedBox(width: m.u(22)),
                  GestureDetector(
                    onTap: onSettingsTap,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: EdgeInsets.all(m.u(6)),
                      child: Icon(
                        Icons.settings,
                        color: palette.textSecondary,
                        size: m.u(34),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
