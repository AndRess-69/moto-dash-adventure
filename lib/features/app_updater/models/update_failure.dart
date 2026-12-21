class UpdateFailure implements Exception {
  const UpdateFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'UpdateFailure($code): $message';
}

class UpdateCanceled extends UpdateFailure {
  const UpdateCanceled() : super('canceled', 'Descarga cancelada.');
}
