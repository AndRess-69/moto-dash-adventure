import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/adventure_colors.dart';
import '../providers/dashboard_providers.dart';

class BottomStatsBar extends ConsumerWidget {
  const BottomStatsBar({
    super.key,
    required this.pageIndex,
    required this.pageCount,
    required this.pageLabel,
    required this.onPrevious,
    required this.onNext,
    this.compact = false,
  });

  final int pageIndex;
  final int pageCount;
  final String pageLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(rideTelemetryProvider).asData?.value;
    final bluetoothConnected = ref.watch(bluetoothConnectedProvider);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AdventureColors.graphiteLight, AdventureColors.graphite],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdventureColors.cyan.withValues(alpha: 0.12)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showBluetooth = constraints.maxWidth >= 720;
          return Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        label: 'DISTANCIA',
                        value: telemetry == null
                            ? '0.00'
                            : telemetry.distanceKm.toStringAsFixed(2),
                        unit: 'km',
                        compact: compact,
                      ),
                    ),
                    _VerticalDivider(compact: compact),
                    Expanded(
                      child: _Stat(
                        label: 'PROMEDIO',
                        value: telemetry == null
                            ? '0'
                            : telemetry.averageKmh.toStringAsFixed(0),
                        unit: 'km/h',
                        compact: compact,
                      ),
                    ),
                    _VerticalDivider(compact: compact),
                    Expanded(
                      child: _Stat(
                        label: 'MÁXIMA',
                        value: telemetry == null
                            ? '0'
                            : telemetry.maxKmh.toStringAsFixed(0),
                        unit: 'km/h',
                        color: AdventureColors.orange,
                        compact: compact,
                      ),
                    ),
                    _VerticalDivider(compact: compact),
                    Expanded(
                      child: _Stat(
                        label: 'TIEMPO',
                        value: _formatDuration(
                          telemetry?.elapsed ?? Duration.zero,
                        ),
                        unit: 'hh:mm:ss',
                        compact: compact,
                      ),
                    ),
                    if (showBluetooth) ...[
                      _VerticalDivider(compact: compact),
                      Expanded(
                        child: _AudioBtStat(
                          connected: bluetoothConnected,
                          compact: compact,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _VerticalDivider(compact: compact),
              SizedBox(width: compact ? 8 : 12),
              _PageControl(
                pageIndex: pageIndex,
                pageCount: pageCount,
                pageLabel: pageLabel,
                onPrevious: onPrevious,
                onNext: onNext,
                compact: compact,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.unit,
    required this.compact,
    this.color = AdventureColors.white,
  });

  final String label;
  final String value;
  final String unit;
  final bool compact;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AdventureColors.muted,
            fontSize: compact ? 7 : 8,
            fontWeight: FontWeight.w700,
            letterSpacing: compact ? 1 : 1.3,
          ),
        ),
        SizedBox(height: compact ? 2 : 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: compact ? 15 : 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                maxLines: 1,
                style: TextStyle(
                  color: AdventureColors.muted,
                  fontSize: compact ? 7 : 8,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AudioBtStat extends StatelessWidget {
  const _AudioBtStat({required this.connected, required this.compact});

  final bool connected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = connected ? AdventureColors.cyan : AdventureColors.orange;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'AUDIO BT',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AdventureColors.muted,
            fontSize: compact ? 7 : 8,
            fontWeight: FontWeight.w700,
            letterSpacing: compact ? 1 : 1.3,
          ),
        ),
        SizedBox(height: compact ? 2 : 3),
        Row(
          children: [
            Container(
              width: compact ? 6 : 7,
              height: compact ? 6 : 7,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                connected ? 'CONECTADO' : 'DESCONECTADO',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: compact ? 9 : 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: compact ? 26 : 34,
      margin: EdgeInsets.symmetric(horizontal: compact ? 4 : 6),
      color: AdventureColors.graphiteLight,
    );
  }
}

class _PageControl extends StatelessWidget {
  const _PageControl({
    required this.pageIndex,
    required this.pageCount,
    required this.pageLabel,
    required this.onPrevious,
    required this.onNext,
    required this.compact,
  });

  final int pageIndex;
  final int pageCount;
  final String pageLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _NavButton(
          icon: Icons.chevron_left,
          enabled: pageIndex > 0,
          onTap: onPrevious,
          compact: compact,
        ),
        SizedBox(width: compact ? 6 : 10),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              pageLabel,
              style: TextStyle(
                color: AdventureColors.cyan,
                fontSize: compact ? 9 : 10,
                fontWeight: FontWeight.w700,
                letterSpacing: compact ? 1.4 : 2,
              ),
            ),
            SizedBox(height: compact ? 4 : 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(pageCount, (index) {
                final active = index == pageIndex;
                return Container(
                  width: active ? (compact ? 13 : 16) : (compact ? 5 : 6),
                  height: compact ? 5 : 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: active
                        ? AdventureColors.cyan
                        : AdventureColors.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ],
        ),
        SizedBox(width: compact ? 6 : 10),
        _NavButton(
          icon: Icons.chevron_right,
          enabled: pageIndex < pageCount - 1,
          onTap: onNext,
          compact: compact,
        ),
      ],
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
    required this.compact,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = enabled
        ? AdventureColors.iceBlue
        : AdventureColors.muted.withValues(alpha: 0.4);
    const size = 30.0;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AdventureColors.graphite,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Icon(icon, size: compact ? 17 : 18, color: color),
      ),
    );
  }
}

String _formatDuration(Duration duration) {
  final hours = duration.inHours.toString().padLeft(2, '0');
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}
