import '../models/apk_inspection.dart';
import '../models/installed_app_info.dart';
import '../models/update_failure.dart';
import '../models/update_manifest.dart';

class UpdateCheckService {
  const UpdateCheckService();

  bool isNewer(InstalledAppInfo installed, UpdateManifest manifest) =>
      manifest.versionCode > installed.versionCode;

  void validateCandidate(InstalledAppInfo installed, UpdateManifest manifest) {
    if (!isNewer(installed, manifest)) {
      throw const UpdateFailure(
        'downgrade',
        'La versión ofrecida no es superior a la instalada.',
      );
    }
    if (manifest.minSupportedVersionCode > installed.versionCode) {
      throw const UpdateFailure(
        'unsupported',
        'Esta actualización requiere una versión instalada más reciente.',
      );
    }
    if (manifest.packageName != installed.packageName) {
      throw const UpdateFailure(
        'package',
        'El paquete de la actualización no coincide.',
      );
    }
  }

  void validateDownloaded(
    InstalledAppInfo installed,
    UpdateManifest manifest,
    ApkInspection apk,
  ) {
    validateCandidate(installed, manifest);
    if (apk.packageName != installed.packageName ||
        apk.packageName != manifest.packageName) {
      throw const UpdateFailure(
        'package',
        'El APK tiene un applicationId distinto.',
      );
    }
    if (apk.versionCode != manifest.versionCode) {
      throw const UpdateFailure(
        'version',
        'La versión del APK no coincide con el manifiesto.',
      );
    }
    if (apk.signatureSha256.isEmpty ||
        !apk.signatureSha256.any(installed.signatureSha256.contains)) {
      throw const UpdateFailure(
        'signature',
        'La firma del APK no coincide con la app instalada.',
      );
    }
  }
}
