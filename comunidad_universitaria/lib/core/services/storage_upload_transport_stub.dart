import 'dart:typed_data';
import 'package:http/http.dart' as http;

import 'storage_upload_transport.dart';

Future<StoragePutResult> uploadPutWithProgressImpl({
  required Uri uri,
  Uint8List? bytes,
  String? filePath,
  required Map<String, String> headers,
  void Function(double progress)? onProgress,
}) async {
  if (bytes == null) {
    throw ArgumentError('Se requiere bytes en la plataforma actual.');
  }
  onProgress?.call(0.1);
  final response = await http.put(uri, headers: headers, body: bytes);
  onProgress?.call(1.0);
  return StoragePutResult(
    statusCode: response.statusCode,
    body: response.body,
  );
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

Future<void> deleteTempFileIfExistsImpl(String? path) async {}
