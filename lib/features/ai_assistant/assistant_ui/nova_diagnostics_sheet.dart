import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dash_v2/theme/dash_palette.dart';
import '../assistant_core/nova_diagnostics.dart';

Future<void> showNovaDiagnosticsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const NovaDiagnosticsSheet(),
    );

class NovaDiagnosticsSheet extends ConsumerWidget {
  const NovaDiagnosticsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(novaDiagnosticStoreProvider);
    final store = ref.read(novaDiagnosticStoreProvider.notifier);
    final palette = DashPalette.night;

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .82,
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          decoration: BoxDecoration(
            color: palette.panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.panelBorder),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.history, color: palette.accent, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Diagnóstico de NOVA',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const Key('nova-diagnostics-clear'),
                    onPressed: records.isEmpty
                        ? null
                        : () async {
                            final accepted = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                backgroundColor: palette.panel,
                                title: Text(
                                  '¿Borrar historial?',
                                  style: TextStyle(color: palette.textPrimary),
                                ),
                                content: Text(
                                  'Se eliminarán ${records.length} registros locales de NOVA.',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(false),
                                    child: const Text('CANCELAR'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(true),
                                    child: const Text('BORRAR'),
                                  ),
                                ],
                              ),
                            );
                            if (accepted != true || !context.mounted) return;
                            await store.clear();
                          },
                    child: const Text('BORRAR TODO'),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: palette.textSecondary),
                    tooltip: 'Cerrar',
                  ),
                ],
              ),
              Text(
                '${records.length} / ${NovaDiagnosticStore.maxRecords} registros · solo locales · sin contenido de WhatsApp',
                style: TextStyle(color: palette.textSecondary, fontSize: 11),
              ),
              const Divider(height: 1),
              Expanded(
                child: records.isEmpty
                    ? Center(
                        child: Text(
                          'Aún no hay interacciones registradas.',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: records.length,
                        itemBuilder: (context, index) {
                          final record = records[index];
                          return ExpansionTile(
                            key: Key('nova-diagnostic-$index'),
                            leading: Icon(
                              _sourceIcon(record.source),
                              color: palette.accent,
                              size: 18,
                            ),
                            title: Text(
                              _formatTime(record.at),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12,
                              ),
                            ),
                            subtitle: Text(
                              '${_sourceLabel(record.source)} · ${record.intent}',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  10,
                                ),
                                child: Text(
                                  _formatDetail(record),
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _sourceIcon(NovaDiagnosticSource source) {
    return switch (source) {
      NovaDiagnosticSource.microphone => Icons.mic,
      NovaDiagnosticSource.text => Icons.keyboard,
      NovaDiagnosticSource.other => Icons.help_outline,
    };
  }

  String _sourceLabel(NovaDiagnosticSource source) {
    return switch (source) {
      NovaDiagnosticSource.microphone => 'MIC',
      NovaDiagnosticSource.text => 'TEXTO',
      NovaDiagnosticSource.other => 'OTRO',
    };
  }

  String _formatTime(DateTime at) {
    final local = at.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)} ${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  String _formatDetail(NovaDiagnosticRecord record) {
    final buffer = StringBuffer()
      ..writeln('Hora: ${record.at.toLocal().toIso8601String()}')
      ..writeln('Fuente: ${_sourceLabel(record.source)}')
      ..writeln('Texto final: ${record.recognizedText}')
      ..writeln('Intent: ${record.intent}')
      ..writeln('Parámetros: ${record.parameters}')
      ..writeln('Motor local: ${record.responseFromLocalEngine}')
      ..writeln('Respuesta: ${record.response}')
      ..writeln('Acción: ${record.action ?? '—'}')
      ..writeln('Resultado: ${record.actionResult ?? '—'}')
      ..writeln('Política: ${record.policyDecision.name}')
      ..writeln('Motivo: ${record.policyReason ?? '—'}')
      ..writeln(
        'STT error: ${record.sttErrorCode ?? '—'} / ${record.sttErrorMessage ?? '—'}',
      )
      ..writeln(
        'TTS error: ${record.ttsErrorCode ?? '—'} / ${record.ttsErrorMessage ?? '—'}',
      )
      ..writeln('STT ms: ${record.recognitionDurationMs ?? '—'}')
      ..writeln('Procesamiento ms: ${record.processingDurationMs ?? '—'}')
      ..write('Respuesta ms: ${record.responseDurationMs ?? '—'}');
    return buffer.toString();
  }
}
