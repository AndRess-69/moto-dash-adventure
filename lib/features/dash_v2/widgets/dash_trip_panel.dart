import 'package:flutter/material.dart';

import '../../../domain/models/trip_session.dart';
import '../models/dash_data.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';
import 'dash_stats_panel.dart';
import 'dash_skewed_panel.dart';

class DashTripPanel extends StatelessWidget {
  const DashTripPanel({
    super.key,
    required this.trip,
    required this.stats,
    required this.data,
    required this.palette,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
    required this.onReset,
  });

  final TripSession trip;
  final List<DashStat> stats;
  final DashData data;
  final DashPalette palette;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onFinish;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final (label, color) = switch (trip.status) {
      TripSessionStatus.idle => ('SIN VIAJE', palette.textSecondary),
      TripSessionStatus.running => ('EN CURSO', const Color(0xFF46E39B)),
      TripSessionStatus.paused => ('PAUSADO', palette.accent),
      TripSessionStatus.finished => ('FINALIZADO', palette.textSecondary),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashSkewedPanel(
          fill: palette.panel,
          border: palette.panelBorder,
          radius: m.u(14),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: m.u(12),
              vertical: m.u(7),
            ),
            child: Row(
              children: [
                Icon(Icons.route, color: color, size: m.u(20)),
                SizedBox(width: m.u(8)),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: m.u(18),
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: m.u(10)),
        Expanded(
          child: DashStatsPanel(stats: stats, data: data, palette: palette),
        ),
        SizedBox(height: m.u(10)),
        _TripControls(
          trip: trip,
          palette: palette,
          onStart: onStart,
          onPause: onPause,
          onResume: onResume,
          onFinish: onFinish,
          onReset: onReset,
        ),
      ],
    );
  }
}

class _TripControls extends StatelessWidget {
  const _TripControls({
    required this.trip,
    required this.palette,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
    required this.onReset,
  });

  final TripSession trip;
  final DashPalette palette;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onFinish;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final buttons = <Widget>[];
    switch (trip.status) {
      case TripSessionStatus.idle:
        buttons.add(
          _button(context, 'INICIAR', Icons.play_arrow, onStart, primary: true),
        );
        break;
      case TripSessionStatus.running:
        buttons.add(_button(context, 'PAUSAR', Icons.pause, onPause));
        buttons.add(_button(context, 'FINALIZAR', Icons.flag, onFinish));
        break;
      case TripSessionStatus.paused:
        buttons.add(
          _button(
            context,
            'REANUDAR',
            Icons.play_arrow,
            onResume,
            primary: true,
          ),
        );
        buttons.add(_button(context, 'FINALIZAR', Icons.flag, onFinish));
        break;
      case TripSessionStatus.finished:
        buttons.add(
          _button(context, 'NUEVO VIAJE', Icons.replay, onStart, primary: true),
        );
        buttons.add(_button(context, 'BORRAR', Icons.delete_outline, onReset));
        break;
    }

    return Wrap(
      spacing: m.u(6),
      runSpacing: m.u(6),
      children: [
        for (final button in buttons)
          SizedBox(width: m.u(112), height: m.u(40), child: button),
      ],
    );
  }

  Widget _button(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onPressed, {
    bool primary = false,
  }) {
    final m = DashMetrics.of(context);
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: m.u(18)),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: m.u(14), fontWeight: FontWeight.w800),
      ),
      style: FilledButton.styleFrom(
        padding: EdgeInsets.symmetric(horizontal: m.u(8)),
        backgroundColor: primary ? palette.accent : palette.panelBorder,
        foregroundColor: primary ? palette.background : palette.textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(m.u(10)),
        ),
      ),
    );
  }
}
