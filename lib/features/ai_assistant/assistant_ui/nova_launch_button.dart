import 'package:flutter/material.dart';

import '../../dash_v2/theme/dash_palette.dart';
import '../assistant_core/nova_activation.dart';
import '../assistant_core/nova_state.dart';

class NovaLaunchButton extends StatelessWidget {
  const NovaLaunchButton({
    super.key,
    required this.open,
    required this.phase,
    required this.status,
    required this.onTap,
  });

  final bool open;
  final NovaConversationPhase phase;
  final NovaStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = DashPalette.night;
    final color = switch (phase) {
      NovaConversationPhase.processing ||
      NovaConversationPhase.error ||
      NovaConversationPhase.permissionRequired => const Color(0xFFFF3B30),
      NovaConversationPhase.speaking ||
      NovaConversationPhase.followup => palette.accent,
      NovaConversationPhase.listening => const Color(0xFFFFB020),
      NovaConversationPhase.ready || NovaConversationPhase.closed =>
        status == NovaStatus.processing
            ? const Color(0xFFFFB020)
            : palette.accent,
    };

    return Semantics(
      button: true,
      label: open ? 'Cerrar NOVA' : 'Abrir NOVA',
      child: Material(
        color: color,
        shape: const CircleBorder(),
        elevation: 6,
        child: IconButton(
          key: const Key('nova-button'),
          onPressed: onTap,
          icon: Icon(
            open ? Icons.close : Icons.auto_awesome,
            color: Colors.black,
            size: 28,
          ),
          tooltip: open ? 'Cerrar NOVA' : 'Abrir NOVA',
        ),
      ),
    );
  }
}
