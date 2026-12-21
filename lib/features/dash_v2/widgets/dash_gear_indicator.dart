import 'package:flutter/material.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';
import 'dash_skewed_panel.dart';

class DashGearIndicator extends StatelessWidget {
  const DashGearIndicator({
    super.key,
    required this.gear,
    required this.label,
    required this.palette,
    this.available = true,
  });

  final int? gear;
  final String label;
  final DashPalette palette;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final text = !available
        ? '—'
        : (gear == null || gear == 0)
        ? 'N'
        : '$gear';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: m.u(150),
          height: m.u(170),
          child: DashSkewedPanel(
            fill: palette.background.withAlpha(0),
            border: palette.accent,
            borderWidth: m.u(4),
            radius: m.u(22),
            skew: -0.12,
            shadows: [
              BoxShadow(
                color: palette.accent.withAlpha(palette.isNight ? 150 : 90),
                blurRadius: m.u(16),
              ),
            ],
            child: Center(
              child: FittedBox(
                child: Text(
                  text,
                  key: const Key('dash-gear-value'),
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: m.u(130),
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: m.u(10)),
        Text(
          label,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: m.u(30),
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
          ),
        ),
        Container(
          width: m.u(80),
          height: m.u(2),
          margin: EdgeInsets.only(top: m.u(2)),
          color: palette.accent,
        ),
      ],
    );
  }
}
