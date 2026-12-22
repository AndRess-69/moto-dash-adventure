import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/update_failure.dart';

abstract class UpdateHttpClient {
  const UpdateHttpClient();

  Future<Map<String, dynamic>> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 20),
  });

  Future<void> download(
    Uri uri,
    String destinationPath, {
    Duration timeout = const Duration(seconds: 20),
    int? maxBytes,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  });
}

class DartIoUpdateHttpClient extends UpdateHttpClient {
  const DartIoUpdateHttpClient();

  static const _userAgent = 'MotoDashAdventure-Updater/0.3.1';

  static UpdateFailure httpFailure(int statusCode) {
    if (statusCode == 401 || statusCode == 403 || statusCode == 429) {
      return UpdateFailure(
        'rate_limit',
        'GitHub rechazó la consulta (HTTP $statusCode).',
      );
    }
    if (statusCode == 404) {
      return const UpdateFailure(
        'not_found',
        'No se encontró la versión publicada (HTTP 404).',
      );
    }
    return UpdateFailure('network', 'Error HTTP $statusCode.');
  }

  @override
  Future<Map<String, dynamic>> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set('User-Agent', _userAgent);
      request.headers.set(
        'Accept',
        uri.host.toLowerCase() == 'api.github.com'
            ? 'application/vnd.github+json'
            : 'application/json',
      );
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode != 200) {
        throw DartIoUpdateHttpClient.httpFailure(response.statusCode);
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const UpdateFailure('manifest', 'Respuesta JSON inválida.');
      }
      return decoded;
    } on SocketException {
      throw const UpdateFailure('network', 'Sin conexión a la red.');
    } on TimeoutException {
      throw const UpdateFailure('timeout', 'Tiempo de espera agotado.');
    } on FormatException {
      throw const UpdateFailure('manifest', 'Respuesta JSON inválida.');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> download(
    Uri uri,
    String destinationPath, {
    Duration timeout = const Duration(seconds: 20),
    int? maxBytes,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final client = HttpClient();
    final file = File(destinationPath);
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set('User-Agent', _userAgent);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw DartIoUpdateHttpClient.httpFailure(response.statusCode);
      }
      final contentLength = response.contentLength;
      if (maxBytes != null && contentLength > maxBytes) {
        await response.drain<void>();
        throw const UpdateFailure('size', 'El APK excede el tamaño permitido.');
      }
      final total = contentLength > 0 ? contentLength : (maxBytes ?? 0);
      var received = 0;
      final sink = file.openWrite(mode: FileMode.write);
      try {
        await for (final chunk in response) {
          if (isCancelled?.call() ?? false) {
            request.abort();
            throw const UpdateCanceled();
          }
          if (maxBytes != null && received + chunk.length > maxBytes) {
            request.abort();
            throw const UpdateFailure(
              'size',
              'El APK excede el tamaño permitido.',
            );
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } on UpdateCanceled {
      _deleteIfExists(file);
      rethrow;
    } on UpdateFailure {
      _deleteIfExists(file);
      rethrow;
    } on SocketException {
      _deleteIfExists(file);
      throw const UpdateFailure('network', 'Descarga interrumpida.');
    } on TimeoutException {
      _deleteIfExists(file);
      throw const UpdateFailure('timeout', 'La descarga tardó demasiado.');
    } finally {
      client.close(force: true);
    }
  }

  void _deleteIfExists(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      return;
    }
  }
}
