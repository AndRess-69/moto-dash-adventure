import 'update_failure.dart';

class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.versionCode,
    required this.packageName,
    required this.apkUrl,
    required this.sha256,
    required this.releaseNotes,
    required this.fileSizeBytes,
    required this.minSupportedVersionCode,
  });

  final String version;
  final int versionCode;
  final String packageName;
  final String apkUrl;
  final String sha256;
  final String releaseNotes;
  final int fileSizeBytes;
  final int minSupportedVersionCode;

  static final _shaPattern = RegExp(r'^[a-fA-F0-9]{64}$');
  static final _packagePattern = RegExp(
    r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
  );

  factory UpdateManifest.fromJson(
    Map<String, dynamic> json, {
    required Set<String> allowedHosts,
    int maxBytes = 400 * 1024 * 1024,
  }) {
    final version = _string(json['version'], 'version');
    final versionCode = _positiveInt(json['versionCode'], 'versionCode');
    final packageName = _string(json['packageName'], 'packageName');
    final apkUrl = _string(json['apkUrl'], 'apkUrl');
    final sha256 = _string(json['sha256'], 'sha256');
    final releaseNotes = json['releaseNotes'] is String
        ? json['releaseNotes'] as String
        : '';
    final fileSizeBytes = _positiveInt(json['fileSizeBytes'], 'fileSizeBytes');
    final minSupportedVersionCode = _nonNegativeInt(
      json['minSupportedVersionCode'],
      'minSupportedVersionCode',
    );

    if (!_packagePattern.hasMatch(packageName)) {
      throw const UpdateFailure(
        'manifest',
        'packageName del manifiesto inválido.',
      );
    }
    final uri = Uri.tryParse(apkUrl);
    if (uri == null ||
        !uri.isScheme('https') ||
        uri.userInfo.isNotEmpty ||
        !allowedHosts.contains(uri.host.toLowerCase()) ||
        !uri.path.toLowerCase().endsWith('.apk')) {
      throw const UpdateFailure(
        'manifest',
        'La URL del APK no está permitida.',
      );
    }
    if (!_shaPattern.hasMatch(sha256)) {
      throw const UpdateFailure('manifest', 'SHA-256 del manifiesto inválido.');
    }
    if (fileSizeBytes > maxBytes) {
      throw const UpdateFailure(
        'manifest',
        'El APK anunciado es demasiado grande.',
      );
    }
    return UpdateManifest(
      version: version,
      versionCode: versionCode,
      packageName: packageName,
      apkUrl: apkUrl,
      sha256: sha256.toLowerCase(),
      releaseNotes: releaseNotes,
      fileSizeBytes: fileSizeBytes,
      minSupportedVersionCode: minSupportedVersionCode,
    );
  }

  static String _string(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw UpdateFailure('manifest', 'Falta $field en el manifiesto.');
    }
    return value.trim();
  }

  static int _positiveInt(Object? value, String field) {
    final parsed = _int(value, field);
    if (parsed <= 0) {
      throw UpdateFailure('manifest', '$field debe ser mayor que cero.');
    }
    return parsed;
  }

  static int _nonNegativeInt(Object? value, String field) {
    final parsed = _int(value, field);
    if (parsed < 0) {
      throw UpdateFailure('manifest', '$field no puede ser negativo.');
    }
    return parsed;
  }

  static int _int(Object? value, String field) {
    if (value is int) return value;
    if (value is num && value == value.roundToDouble()) return value.toInt();
    throw UpdateFailure('manifest', '$field debe ser un número entero.');
  }
}
