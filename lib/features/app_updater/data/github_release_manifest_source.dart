import '../config/update_config.dart';
import '../models/update_failure.dart';
import '../models/update_manifest.dart';
import 'update_http_client.dart';

abstract class ManifestSource {
  const ManifestSource();

  Future<UpdateManifest> load();
}

class GitHubReleaseManifestSource extends ManifestSource {
  const GitHubReleaseManifestSource({
    required this.config,
    required this.client,
  });

  final UpdateConfig config;
  final UpdateHttpClient client;

  @override
  Future<UpdateManifest> load() async {
    if (!config.enabled) {
      throw const UpdateFailure(
        'disabled',
        'El actualizador no está configurado.',
      );
    }
    final release = await client.getJson(
      config.releasesApi,
      timeout: config.timeout,
    );
    final draft = release['draft'] == true;
    final prerelease = release['prerelease'] == true;
    if (draft || (prerelease && !config.allowPrerelease)) {
      throw const UpdateFailure(
        'channel',
        'No hay una versión estable publicada.',
      );
    }
    final assets = release['assets'];
    if (assets is! List) {
      throw const UpdateFailure('manifest', 'El release no contiene assets.');
    }
    final asset = assets
        .whereType<Map<String, dynamic>>()
        .cast<Map<String, dynamic>>()
        .where((item) => item['name'] == config.manifestAssetName)
        .cast<Map<String, dynamic>>()
        .toList();
    if (asset.isEmpty) {
      throw UpdateFailure(
        'manifest',
        'Falta el asset ${config.manifestAssetName} en el release.',
      );
    }
    final url = asset.first['browser_download_url'];
    if (url is! String) {
      throw const UpdateFailure('manifest', 'URL del manifiesto inválida.');
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !config.allows(uri)) {
      throw const UpdateFailure(
        'manifest',
        'La URL del manifiesto no está permitida.',
      );
    }
    final json = await client.getJson(uri, timeout: config.timeout);
    return UpdateManifest.fromJson(
      json,
      allowedHosts: config.allowedHosts,
      maxBytes: config.maxDownloadBytes,
    );
  }
}
