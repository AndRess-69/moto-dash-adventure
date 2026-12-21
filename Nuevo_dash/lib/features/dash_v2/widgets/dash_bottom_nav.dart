import 'package:flutter/material.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';
import 'dash_skewed_panel.dart';

class DashBottomNav extends StatelessWidget {
  const DashBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.palette,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final DashPalette palette;

  static const _tabs = <(IconData, String)>[
    (Icons.speed, 'DASH'),
    (Icons.location_on, 'MAPA'),
    (Icons.play_arrow, 'MEDIA'),
  ];

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    return Row(
      children: [
        for (var i = 0; i < _tabs.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: m.u(5)),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: _Tab(
                  icon: _tabs[i].$1,
                  label: _tabs[i].$2,
                  selected: i == selectedIndex,
                  palette: palette,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.palette,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final DashPalette palette;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final fg = selected ? palette.onAccent : palette.textPrimary;
    return DashSkewedPanel(
      fill: selected ? palette.accent : palette.panel,
      border: selected ? null : palette.panelBorder,
      radius: m.u(16),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: m.u(38)),
            SizedBox(width: m.u(14)),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: m.u(32),
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
