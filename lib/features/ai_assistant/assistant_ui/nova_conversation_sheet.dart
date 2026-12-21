import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../presentation/providers/settings_providers.dart';
import '../../dash_v2/theme/dash_palette.dart';
import '../assistant_core/nova_activation.dart';
import '../assistant_core/nova_providers.dart';
import '../assistant_core/nova_state.dart';
import '../assistant_voice/speech_recognition_provider.dart';

class NovaConversationSheet extends ConsumerStatefulWidget {
  const NovaConversationSheet({super.key});

  @override
  ConsumerState<NovaConversationSheet> createState() =>
      _NovaConversationSheetState();
}

class _NovaConversationSheetState extends ConsumerState<NovaConversationSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(novaDraftProvider);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    ref.read(novaDraftProvider.notifier).state = '';
    unawaited(ref.read(novaActivationRouterProvider.notifier).submitText(text));
  }

  void _handleMic() {
    unawaited(
      ref
          .read(novaActivationRouterProvider.notifier)
          .activateMic(source: NovaActivationSource.screenButton),
    );
  }

  void _close() {
    ref.read(novaActivationRouterProvider.notifier).closeConversation();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(novaControllerProvider);
    final speech = ref.watch(speechRecognitionProvider);
    final conversation = ref.watch(novaActivationRouterProvider);
    final settings = ref.watch(appSettingsProvider);
    final palette = DashPalette.night;
    final statusLabel = _conversationLabel(conversation.phase, state.status);
    final errorMessage = conversation.errorMessage ?? speech.errorMessage;

    return Material(
      color: palette.panel,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 6),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: palette.accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  'NOVA',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: _StatusChip(status: state.status)),
                IconButton(
                  key: const Key('nova-close'),
                  onPressed: _close,
                  icon: Icon(Icons.close, color: palette.textSecondary),
                  tooltip: 'Cerrar',
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.panelBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 6, 2),
            child: Row(
              children: [
                KeyedSubtree(
                  key: const Key('nova-stt-status'),
                  child: _ConversationStatusLine(
                    label: statusLabel,
                    phase: conversation.phase,
                  ),
                ),
                const Spacer(),
                if (conversation.phase == NovaConversationPhase.listening)
                  IconButton(
                    key: const Key('nova-stt-cancel'),
                    onPressed: _close,
                    icon: Icon(Icons.stop, color: palette.warning, size: 18),
                    tooltip: 'Cancelar escucha',
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 30,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              itemCount: state.messages.length,
              itemBuilder: (context, index) {
                final message = state.messages[index];
                final isUser = message.role == NovaMessageRole.user;
                return Align(
                  alignment: isUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    constraints: const BoxConstraints(maxWidth: 300),
                    decoration: BoxDecoration(
                      color: isUser ? palette.panelBorder : palette.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      message.text,
                      style: TextStyle(
                        color: isUser
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (speech.partialText != null && speech.partialText!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                key: const Key('nova-stt-partial'),
                speech.partialText!,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (speech.finalText != null && speech.finalText!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                key: const Key('nova-stt-final'),
                speech.finalText!,
                style: TextStyle(color: palette.accent, fontSize: 11),
              ),
            ),
          if (errorMessage != null && errorMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                key: const Key('nova-stt-error'),
                errorMessage,
                style: TextStyle(color: palette.warning, fontSize: 10),
              ),
            ),
          if (!settings.novaEnabled)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'NOVA desactivado en ajustes.',
                style: TextStyle(color: Color(0xFFFFB020), fontSize: 10),
              ),
            ),
          if (!state.ttsAvailable)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'TTS no disponible: respuestas en pantalla.',
                style: TextStyle(color: palette.warning, fontSize: 10),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('nova-input'),
                    controller: _controller,
                    enabled: settings.novaEnabled,
                    onChanged: (value) =>
                        ref.read(novaDraftProvider.notifier).state = value,
                    onSubmitted: (_) => _send(),
                    style: TextStyle(color: palette.textPrimary, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Pregunta por tu velocidad o tu viaje',
                      hintStyle: TextStyle(
                        color: palette.inactive,
                        fontSize: 11,
                      ),
                      filled: true,
                      fillColor: palette.background,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: palette.panelBorder),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  key: const Key('nova-mic'),
                  onPressed:
                      settings.novaEnabled &&
                          settings.novaMicEnabled &&
                          conversation.canListen
                      ? _handleMic
                      : null,
                  icon: Icon(
                    conversation.phase == NovaConversationPhase.listening
                        ? Icons.mic
                        : Icons.mic_none,
                    color: settings.novaEnabled && settings.novaMicEnabled
                        ? palette.accent
                        : palette.inactive,
                    size: 20,
                  ),
                  tooltip: 'Hablar',
                ),
                const SizedBox(width: 2),
                IconButton(
                  key: const Key('nova-send'),
                  onPressed: settings.novaEnabled ? _send : null,
                  icon: Icon(Icons.send, color: palette.accent, size: 20),
                  tooltip: 'Enviar',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _conversationLabel(NovaConversationPhase phase, NovaStatus novaStatus) {
  if (phase == NovaConversationPhase.speaking ||
      novaStatus == NovaStatus.speaking) {
    return 'NOVA RESPONDIENDO';
  }
  return switch (phase) {
    NovaConversationPhase.ready => 'LISTO',
    NovaConversationPhase.listening => 'ESCUCHANDO',
    NovaConversationPhase.processing => 'PROCESANDO',
    NovaConversationPhase.speaking => 'NOVA RESPONDIENDO',
    NovaConversationPhase.followup => 'CONVERSACIÓN ACTIVA',
    NovaConversationPhase.error => 'ERROR',
    NovaConversationPhase.permissionRequired => 'PERMISO REQUERIDO',
    NovaConversationPhase.closed => 'LISTO',
  };
}

class _ConversationStatusLine extends StatelessWidget {
  const _ConversationStatusLine({required this.label, required this.phase});

  final String label;
  final NovaConversationPhase phase;

  @override
  Widget build(BuildContext context) {
    final palette = DashPalette.night;
    final color = switch (phase) {
      NovaConversationPhase.error ||
      NovaConversationPhase.permissionRequired => const Color(0xFFFF3B30),
      NovaConversationPhase.listening ||
      NovaConversationPhase.followup => palette.accent,
      NovaConversationPhase.speaking => const Color(0xFF9AD9FF),
      NovaConversationPhase.processing => const Color(0xFFFFB020),
      NovaConversationPhase.ready ||
      NovaConversationPhase.closed => palette.textSecondary,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final NovaStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = DashPalette.night;
    final color = switch (status) {
      NovaStatus.available => palette.accent,
      NovaStatus.processing => const Color(0xFFFFB020),
      NovaStatus.speaking => const Color(0xFF9AD9FF),
      NovaStatus.error => const Color(0xFFFF3B30),
    };
    final label = switch (status) {
      NovaStatus.available => 'DISPONIBLE',
      NovaStatus.processing => 'PROCESANDO',
      NovaStatus.speaking => 'HABLANDO',
      NovaStatus.error => 'ERROR',
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
