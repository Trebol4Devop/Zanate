import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'storage_upload_transport.dart';

@JS('XMLHttpRequest')
extension type _JSXMLHttpRequest._(JSObject _) implements JSObject {
  external factory _JSXMLHttpRequest();
  external void open(String method, String url, [bool async]);
  external void setRequestHeader(String name, String value);
  external void send([JSAny? body]);
  external int get status;
  external String get responseText;
  external _JSXMLHttpRequestUpload get upload;
  external set onload(JSFunction? handler);
  external set onerror(JSFunction? handler);
  external set onabort(JSFunction? handler);
}

@JS()
extension type _JSXMLHttpRequestUpload._(JSObject _) implements JSObject {
  external set onprogress(JSFunction? handler);
}

@JS()
extension type _JSProgressEvent._(JSObject _) implements JSObject {
  external bool get lengthComputable;
  external num get loaded;
  external num get total;
}

@JS('zanateMediaCompressor')
external _JSZanateMediaCompressor? get _mediaCompressor;

@JS()
extension type _JSZanateMediaCompressor._(JSObject _) implements JSObject {
  external JSPromise<_JSWebImageResult?> compressImage(
    JSUint8Array rawBytes,
    int maxDimension,
    double quality,
    int maxOutputBytes,
  );

  external JSPromise<_JSWebVideoResult?> compressVideo(
    JSUint8Array rawBytes,
    _JSWebVideoOptions options,
    JSFunction? onProgress,
  );
}

@JS()
extension type _JSWebImageResult._(JSObject _) implements JSObject {
  external JSUint8Array? get bytes;
  external String? get ext;
  external String? get contentType;
}

@JS()
@anonymous
extension type _JSWebVideoOptions._(JSObject _) implements JSObject {
  external factory _JSWebVideoOptions({
    int videoBitrate,
    int maxMinor,
    int frameRate,
  });
}

@JS()
extension type _JSWebVideoResult._(JSObject _) implements JSObject {
  external bool? get skipped;
  external JSUint8Array? get bytes;
  external String? get ext;
  external String? get contentType;
  external int? get elapsedMs;
}

Future<WebCompressedImageResult?> compressImageOnWebImpl(
  Uint8List rawBytes, {
  required int maxDimension,
  required double quality,
  required int maxOutputBytes,
}) async {
  final compressor = _mediaCompressor;
  if (compressor == null) return null;
  try {
    final result = await compressor
        .compressImage(rawBytes.toJS, maxDimension, quality, maxOutputBytes)
        .toDart;
    final bytes = result?.bytes?.toDart;
    if (bytes == null || bytes.isEmpty) return null;
    return WebCompressedImageResult(
      bytes: bytes,
      ext: result?.ext ?? 'webp',
      contentType: result?.contentType ?? 'image/webp',
    );
  } catch (_) {
    return null;
  }
}

Future<WebCompressedVideoResult?> compressVideoOnWebImpl(
  Uint8List rawBytes, {
  required int videoBitrate,
  required int maxMinor,
  required int frameRate,
  void Function(double progress)? onProgress,
}) async {
  final compressor = _mediaCompressor;
  if (compressor == null) return null;
  try {
    final options = _JSWebVideoOptions(
      videoBitrate: videoBitrate,
      maxMinor: maxMinor,
      frameRate: frameRate,
    );
    final JSFunction? progressFn = onProgress == null
        ? null
        : ((JSNumber value) {
            onProgress(value.toDartDouble.clamp(0.0, 1.0));
          }).toJS;

    final result = await compressor
        .compressVideo(rawBytes.toJS, options, progressFn)
        .toDart;
    if (result == null || result.skipped == true) {
      return null;
    }
    final bytes = result.bytes?.toDart;
    if (bytes == null || bytes.isEmpty) {
      return null;
    }
    return WebCompressedVideoResult(
      bytes: bytes,
      ext: result.ext ?? 'mp4',
      contentType: result.contentType ?? 'video/mp4',
      elapsedMs: result.elapsedMs ?? 0,
    );
  } catch (_) {
    return null;
  }
}

Future<StoragePutResult> uploadPutWithProgressImpl({
  required Uri uri,
  Uint8List? bytes,
  String? filePath,
  required Map<String, String> headers,
  void Function(double progress)? onProgress,
}) {
  if (bytes == null) {
    return Future<StoragePutResult>.error(
      ArgumentError('En Web se requiere bytes para uploadPutWithProgress.'),
    );
  }

  final completer = Completer<StoragePutResult>();
  final xhr = _JSXMLHttpRequest();
  xhr.open('PUT', uri.toString(), true);
  headers.forEach((key, value) {
    xhr.setRequestHeader(key, value);
  });

  onProgress?.call(0.02);

  if (onProgress != null) {
    xhr.upload.onprogress = ((_JSProgressEvent event) {
      if (event.lengthComputable && event.total > 0) {
        final ratio = (event.loaded / event.total).clamp(0.0, 1.0) * 0.96;
        onProgress(ratio);
      }
    }).toJS;
  }

  xhr.onload = ((JSAny? _) {
    if (!completer.isCompleted) {
      onProgress?.call(1.0);
      completer.complete(
        StoragePutResult(
          statusCode: xhr.status,
          body: xhr.responseText,
        ),
      );
    }
  }).toJS;

  xhr.onerror = ((JSAny? _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('Error de red al subir el archivo.'),
      );
    }
  }).toJS;

  xhr.onabort = ((JSAny? _) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('La subida fue cancelada.'),
      );
    }
  }).toJS;

  xhr.send(bytes.toJS);
  return completer.future;
}

Future<void> deleteTempFileIfExistsImpl(String? path) async {
  // No-op en Web.
}
