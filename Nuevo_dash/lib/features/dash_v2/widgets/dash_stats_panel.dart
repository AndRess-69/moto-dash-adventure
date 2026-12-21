import 'package:flutter/material.dart';
import '../models/dash_data.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';
import 'dash_skewed_panel.dart';

/// Muestra las estadísticas elegidas (recomendado: 3 de las 4).
class DashStatsPanel extends StatelessWidget {
  const DashStatsPanel({
    super.key,
    required this.stats,
    required this.data,
    required this.palette,
  }) : assert(stats.length >= 1 && stats.length <= 4);

  final List<DashStat> stats;
  final DashData data;
  final DashPalette palette;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    return Column(
      children: [
        for (var i = 0; i < stats.length; i++) ...[
          if (i > 0) SizedBox(height: m.u(14)),
          Expanded(
              child:
                  DashStatCard(stat: stats[i], data: data, palette: palette)),
        ],
      ],
    );
  }
}

class DashStatCard extends StatelessWidget {
  const DashStatCard({
    super.key,
    required this.stat,
    required this.data,
    required this.palette,
  });

  final DashStat stat;
  final DashData data;
  final DashPalette palette;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final (value, unit) = stat.format(data);
    return DashSkewedPanel(
      fill: palette.panel,
      border: palette.panelBorder,
      radius: m.u(18),
      child: Row(
        children: [
          SizedBox(
            width: m.u(84),
            child: Icon(stat.icon, size: m.u(46), color: palette.textPrimary),
          ),
          Container(
            width: m.u(1.5),
            margin: EdgeInsets.symmetric(vertical: m.u(12)),
            color: palette.panelBorder,
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: m.u(14), right: m.u(8)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stat.label,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: m.u(22),
                      fontWeight: FontWeight.w700,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(
                        text: value,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: m.u(46),
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                        ),
                        children: [
                          if (unit.isNotEmpty)
                            TextSpan(
                              text: unit,
                              style: TextStyle(
                                fontSize: m.u(28),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
