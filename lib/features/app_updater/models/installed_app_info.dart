import 'update_failure.dart';

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.signatureSha256,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final List<String> signatureSha256;

  factory InstalledAppInfo.fromMap(Object? value) {
    if (value is! Map) {
      throw const UpdateFailure(
        'installed_info',
        'No se pudo leer la app instalada.',
      );
    }
    final packageName = value['packageName'];
    final versionName = value['versionName'];
    final versionCode = value['versionCode'];
    final signatures = value['signatureSha256'];
    if (packageName is! String ||
        versionName is! String ||
        versionCode is! int ||
        signatures is! List) {
      throw const UpdateFailure(
        'installed_info',
        'Datos de la app instalada incompletos.',
      );
    }
    return InstalledAppInfo(
      packageName: packageName,
      versionName: versionName,
      versionCode: versionCode,
      signatureSha256: signatures.whereType<String>().toList(growable: false),
    );
  }

  String get versionLabel => '$versionName ($versionCode)';
}
