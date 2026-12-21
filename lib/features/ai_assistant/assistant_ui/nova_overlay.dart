import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../assistant_core/nova_activation.dart';
import '../assistant_core/nova_providers.dart';
import 'nova_conversation_sheet.dart';
import 'nova_launch_button.dart';

class NovaOverlay extends ConsumerWidget {
  const NovaOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(novaPanelOpenProvider);
    final phase = ref.watch(
      novaActivationRouterProvider.select((state) => state.phase),
    );
    final status = ref.watch(
      novaControllerProvider.select((state) => state.status),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math.min(
          constraints.maxWidth / 1440,
          constraints.maxHeight / 720,
        );
        final buttonSize = (56 * scale).clamp(42.0, 64.0).toDouble();
        final right = (14 * scale + 4).clamp(8.0, 18.0).toDouble();
        final bottom = (76 * scale + 8).clamp(40.0, 84.0).toDouble();
        final panelWidth = math.min(360.0, constraints.maxWidth - 24);
        final panelHeight = math.min(
          300.0,
          math.max(180.0, constraints.maxHeight - bottom - buttonSize - 16),
        );

        return Stack(
          children: [
            Positioned(
              right: right,
              bottom: bottom,
              child: NovaLaunchButton(
                open: open,
                phase: phase,
                status: status,
                onTap: () => ref
                    .read(novaActivationRouterProvider.notifier)
                    .togglePanel(),
              ),
            ),
            if (open)
              Positioned(
                right: right,
                bottom: bottom + buttonSize + 8,
                width: panelWidth,
                height: panelHeight,
                child: const NovaConversationSheet(),
              ),
          ],
        );
      },
    );
  }
}
