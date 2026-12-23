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

/// Elimina un archivo temporal local si existe (no-op en Web).
Future<void> deleteTempFileIfExists(String? path) {
  return impl.deleteTempFileIfExistsImpl(path);
}
