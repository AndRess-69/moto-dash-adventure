import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/adventure_colors.dart';
import '../state/update_providers.dart';
import '../state/update_state.dart';

class UpdateSettingsSection extends ConsumerWidget {
  const UpdateSettingsSection({super.key});

  static const _title = TextStyle(
    color: AdventureColors.white,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );
  static const _subtitle = TextStyle(
    color: AdventureColors.muted,
    fontSize: 10,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final manifest = state.manifest;
    final busy =
        state.status == UpdateStatus.checking ||
        state.status == UpdateStatus.downloading ||
        state.status == UpdateStatus.verifying;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.system_update, color: AdventureColors.cyan),
          title: const Text('Versión instalada', style: _title),
          subtitle: Text(
            state.installed?.versionLabel ?? 'Consultando…',
            style: _subtitle,
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Estado de actualización', style: _title),
          subtitle: Text(
            state.message ?? _statusLabel(state.status),
            style: _subtitle,
          ),
        ),
        if (manifest != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Disponible: ${manifest.version} (${manifest.versionCode})',
              style: _title,
            ),
            subtitle: Text(
              '${_formatBytes(manifest.fileSizeBytes)}\n${manifest.releaseNotes}',
              style: _subtitle,
            ),
            isThreeLine: manifest.releaseNotes.isNotEmpty,
          ),
        if (state.status == UpdateStatus.downloading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: LinearProgressIndicator(
              value: state.progress > 0 ? state.progress : null,
              color: AdventureColors.cyan,
              backgroundColor: AdventureColors.graphiteLight,
              minHeight: 4,
            ),
          ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              state.error!,
              style: const TextStyle(
                color: AdventureColors.orange,
                fontSize: 10,
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              key: const Key('update-check-button'),
              onPressed: busy ? null : controller.check,
              child: const Text('BUSCAR'),
            ),
            TextButton(
              key: const Key('update-download-button'),
              onPressed: state.status == UpdateStatus.available
                  ? controller.download
                  : null,
              child: const Text('DESCARGAR'),
            ),
            TextButton(
              key: const Key('update-install-button'),
              onPressed: state.status == UpdateStatus.ready
                  ? controller.install
                  : null,
              child: const Text('INSTALAR'),
            ),
            if (state.status == UpdateStatus.downloading)
              TextButton(
                key: const Key('update-cancel-button'),
                onPressed: controller.cancel,
                child: const Text('CANCELAR'),
              ),
          ],
        ),
      ],
    );
  }

  static String _statusLabel(UpdateStatus status) {
    switch (status) {
      case UpdateStatus.idle:
        return 'Sin comprobaciones recientes';
      case UpdateStatus.checking:
        return 'Comprobando…';
      case UpdateStatus.available:
        return 'Actualización disponible';
      case UpdateStatus.downloading:
        return 'Descargando…';
      case UpdateStatus.verifying:
        return 'Verificando…';
      case UpdateStatus.ready:
        return 'Lista para instalar';
      case UpdateStatus.installing:
        return 'Abriendo instalador…';
      case UpdateStatus.error:
        return 'Error';
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
