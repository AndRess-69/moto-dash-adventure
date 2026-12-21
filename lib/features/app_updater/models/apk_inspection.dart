import 'update_failure.dart';

class ApkInspection {
  const ApkInspection({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.signatureSha256,
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final List<String> signatureSha256;

  factory ApkInspection.fromMap(Object? value) {
    if (value is! Map) {
      throw const UpdateFailure(
        'apk_invalid',
        'No se pudo inspeccionar el APK.',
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
        'apk_invalid',
        'El APK no contiene metadatos válidos.',
      );
    }
    return ApkInspection(
      packageName: packageName,
      versionName: versionName,
      versionCode: versionCode,
      signatureSha256: signatures.whereType<String>().toList(growable: false),
    );
  }
}
