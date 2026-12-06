import 'package:flutter/material.dart';

import '../../core/theme/adventure_colors.dart';

class AdventurePanel extends StatelessWidget {
  const AdventurePanel({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.accent = AdventureColors.cyan,
    this.padding = const EdgeInsets.all(14),
    this.clipContent = false,
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final Color accent;
  final EdgeInsets padding;
  final bool clipContent;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 280;
        final effectivePadding = compact ? const EdgeInsets.all(8) : padding;
        final headerGap = compact ? 6.0 : 10.0;

        final content = Padding(
          padding: effectivePadding,
          child: title == null
              ? child
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PanelHeader(
                      title: title!,
                      trailing: trailing,
                      accent: accent,
                      compact: compact,
                    ),
                    SizedBox(height: headerGap),
                    Expanded(child: child),
                  ],
                ),
        );

        return Container(
          decoration: BoxDecoration(
            color: AdventureColors.graphiteLight,
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: clipContent ? Clip.antiAlias : Clip.none,
          child: content,
        );
      },
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.title,
    required this.accent,
    required this.compact,
    this.trailing,
  });

  final String title;
  final Color accent;
  final bool compact;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: compact ? 2.5 : 3,
          height: compact ? 12 : 14,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
            boxShadow: [
              BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 8),
            ],
          ),
        ),
        SizedBox(width: compact ? 6 : 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AdventureColors.soft,
              fontFamily: 'BarlowCondensed',
              fontSize: compact ? 11 : 13,
              fontWeight: FontWeight.w600,
              letterSpacing: compact ? 1.3 : 1.8,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AdventureColors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AdventureColors.orange,
          fontFamily: 'BarlowCondensed',
          fontSize: 10,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}
