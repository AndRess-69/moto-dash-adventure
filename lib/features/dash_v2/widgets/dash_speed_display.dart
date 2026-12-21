import 'package:flutter/material.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';

class DashSpeedDisplay extends StatelessWidget {
  const DashSpeedDisplay({
    super.key,
    required this.speedKmh,
    required this.palette,
    this.available = true,
  });

  final double speedKmh;
  final DashPalette palette;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          available ? speedKmh.round().toString() : '—',
          key: const Key('dash-speed-value'),
          maxLines: 1,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: m.u(190),
            height: 1.0,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          'KM/H',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: m.u(44),
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}
