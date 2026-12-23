import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'storage_upload_transport.dart';

const int _chunkSize = 64 * 1024; // 64 KB por chunk

Future<StoragePutResult> uploadPutWithProgressImpl({
  required Uri uri,
  Uint8List? bytes,
  String? filePath,
  required Map<String, String> headers,
  void Function(double progress)? onProgress,
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 30);

  try {
    final File? file =
        (filePath != null && filePath.isNotEmpty) ? File(filePath) : null;
    final int totalBytes;
    if (file != null) {
      totalBytes = await file.length();
    } else if (bytes != null) {
      totalBytes = bytes.length;
    } else {
      throw ArgumentError('Se requiere bytes o filePath para uploadPutWithProgress.');
    }

    final request = await client.putUrl(uri);
    headers.forEach((key, value) {
      request.headers.set(key, value);
    });
    request.contentLength = totalBytes;

    onProgress?.call(0.02);

    int sent = 0;
    int sinceFlush = 0;
    const int flushThreshold = 256 * 1024;
    double lastReported = 0.02;

    Future<void> writeChunk(List<int> chunk) async {
      request.add(chunk);
      sent += chunk.length;
      sinceFlush += chunk.length;
      if (sinceFlush >= flushThreshold) {
        sinceFlush = 0;
        await request.flush();
      }
      if (onProgress == null || totalBytes <= 0) return;
      // Reservamos el último 4% para la confirmación HTTP del servidor.
      final ratio = (sent / totalBytes).clamp(0.0, 1.0) * 0.96;
      if (ratio - lastReported >= 0.01 || sent >= totalBytes) {
        lastReported = ratio;
        onProgress(ratio);
      }
    }

    if (file != null) {
      final stream = file.openRead();
      await for (final chunk in stream) {
        await writeChunk(chunk);
      }
    } else if (bytes != null) {
      for (int offset = 0; offset < bytes.length; offset += _chunkSize) {
        final end = (offset + _chunkSize < bytes.length)
            ? offset + _chunkSize
            : bytes.length;
        await writeChunk(Uint8List.sublistView(bytes, offset, end));
      }
    }

    final response = await request.close();
    final responseBody = await utf8.decoder.bind(response).join();
    onProgress?.call(1.0);
    return StoragePutResult(
      statusCode: response.statusCode,
      body: responseBody,
    );
  } finally {
    client.close(force: false);
  }
}

Future<WebCompressedImageResult?> compressImageOnWebImpl(
  Uint8List rawBytes, {
  required int maxDimension,
  required double quality,
  required int maxOutputBytes,
}) async => null;

Future<WebCompressedVideoResult?> compressVideoOnWebImpl(
  Uint8List rawBytes, {
  required int videoBitrate,
  required int maxMinor,
  required int frameRate,
  void Function(double progress)? onProgress,
}) async => null;

Future<void> deleteTempFileIfExistsImpl(String? path) async {
  if (path == null || path.isEmpty) return;
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // Limpieza best-effort
  }
}
