import 'dart:typed_data';

import 'storage_upload_transport_stub.dart'
    if (dart.library.io) 'storage_upload_transport_io.dart'
    if (dart.library.js_interop) 'storage_upload_transport_web.dart'
    as impl;

class StoragePutResult {
  final int statusCode;
  final String body;

  const StoragePutResult({
    required this.statusCode,
    required this.body,
  });
}

class WebCompressedImageResult {
  final Uint8List bytes;
  final String ext;
  final String contentType;

  const WebCompressedImageResult({
    required this.bytes,
    required this.ext,
    required this.contentType,
  });
}

class WebCompressedVideoResult {
  final Uint8List bytes;
  final String ext;
  final String contentType;
  final int elapsedMs;

  const WebCompressedVideoResult({
    required this.bytes,
    required this.ext,
    required this.contentType,
    required this.elapsedMs,
  });
}

/// Ejecuta un HTTP PUT con progreso real de subida.
/// En IO (Android/iOS/Desktop) hace streaming por chunks desde [filePath] o [bytes]
/// sin cargar el archivo completo en RAM; en Web usa XMLHttpRequest con `upload.onprogress`.
Future<StoragePutResult> uploadPutWithProgress({
  required Uri uri,
  Uint8List? bytes,
  String? filePath,
  required Map<String, String> headers,
  void Function(double progress)? onProgress,
}) {
  return impl.uploadPutWithProgressImpl(
    uri: uri,
    bytes: bytes,
    filePath: filePath,
    headers: headers,
    onProgress: onProgress,
  );
}

/// Comprime una imagen en navegador vía `<canvas>` + `createImageBitmap` (no-op en IO).
Future<WebCompressedImageResult?> compressImageOnWeb(
  Uint8List rawBytes, {
  int maxDimension = 1280,
  double quality = 0.78,
  int maxOutputBytes = 2 * 1024 * 1024,
}) {
  return impl.compressImageOnWebImpl(
    rawBytes,
    maxDimension: maxDimension,
    quality: quality,
    maxOutputBytes: maxOutputBytes,
  );
}

/// Comprime un video en navegador vía WebCodecs + Mediabunny (no-op en IO).
Future<WebCompressedVideoResult?> compressVideoOnWeb(
  Uint8List rawBytes, {
  int videoBitrate = 1100000,
  int maxMinor = 540,
  int frameRate = 24,
  void Function(double progress)? onProgress,
}) {
  return impl.compressVideoOnWebImpl(
    rawBytes,
    videoBitrate: videoBitrate,
    maxMinor: maxMinor,
    frameRate: frameRate,
    onProgress: onProgress,
  );
}

/// Elimina un archivo temporal local si existe (no-op en Web).
Future<void> deleteTempFileIfExists(String? path) {
  return impl.deleteTempFileIfExistsImpl(path);
}
